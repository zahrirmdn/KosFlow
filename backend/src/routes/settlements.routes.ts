import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, desc, eq, inArray, isNull, or } from 'drizzle-orm';
import { db } from '../db/index.js';
import { groupMembers, groups, settlements, wallets } from '../db/schema.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { AppError } from '../services/errors.js';
import { confirmSettlement, rejectSettlement } from '../services/expense.service.js';
import { ErrorResponseSchema, UuidSchema } from '../validators/common.validator.js';
import { GroupIdParamSchema } from '../validators/groups.validator.js';
import {
  ConfirmSettlementSchema,
  CreateSettlementSchema,
  GroupSettlementsResponseSchema,
  MatchCandidatesQuerySchema,
  MatchCandidatesResponseSchema,
  RejectSettlementSchema,
  SettlementDtoSchema,
} from '../validators/settlements.validator.js';

function serializeSettlement(row: typeof settlements.$inferSelect) {
  return {
    id: row.id,
    groupId: row.groupId,
    fromMemberId: row.fromMemberId,
    toMemberId: row.toMemberId,
    amountIdr: row.amountIdr,
    fromWalletId: row.fromWalletId,
    toWalletId: row.toWalletId,
    status: row.status,
    note: row.note,
    rejectionReason: row.rejectionReason,
    ocrExtractedAmountIdr: row.ocrExtractedAmountIdr,
    ocrRawSnippet: row.ocrRawSnippet,
    createdByUserId: row.createdByUserId,
    confirmedByUserId: row.confirmedByUserId,
    confirmedAt: row.confirmedAt ? row.confirmedAt.toISOString() : null,
    createdAt: row.createdAt.toISOString(),
  };
}

// ============================================================================
// Group-scoped settlement creation (/api/v1/groups/:id/settlements)
// ============================================================================

export const groupSettlementsRoutes = new OpenAPIHono<AppEnv>();
groupSettlementsRoutes.use('*', requireAuth);

const listGroupSettlementsRoute = createRoute({
  method: 'get',
  path: '/{id}/settlements',
  tags: ['Settlements'],
  summary: 'Daftar riwayat & pengajuan pelunasan di dalam grup kos',
  security: [{ BearerAuth: [] }],
  request: {
    params: GroupIdParamSchema,
  },
  responses: {
    200: {
      description: 'Daftar pelunasan grup',
      content: {
        'application/json': { schema: GroupSettlementsResponseSchema },
      },
    },
    403: {
      description: 'Bukan anggota grup',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Grup tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupSettlementsRoutes.openapi(listGroupSettlementsRoute, async (c) => {
  const userId = c.get('userId');
  const { id: groupId } = c.req.valid('param');

  const [group] = await db
    .select({ id: groups.id })
    .from(groups)
    .where(and(eq(groups.id, groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
    .limit(1);

  if (!group) {
    throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
  }

  const [callerMember] = await db
    .select({ id: groupMembers.id })
    .from(groupMembers)
    .where(
      and(
        eq(groupMembers.groupId, groupId),
        eq(groupMembers.userId, userId),
        eq(groupMembers.isActive, true)
      )
    )
    .limit(1);

  if (!callerMember) {
    throw new AppError(403, 'NotGroupMember', 'Anda bukan anggota aktif dari grup ini.');
  }

  const [rows, members] = await Promise.all([
    db
      .select()
      .from(settlements)
      .where(eq(settlements.groupId, groupId))
      .orderBy(desc(settlements.createdAt)),
    db
      .select({ id: groupMembers.id, displayName: groupMembers.displayName })
      .from(groupMembers)
      .where(eq(groupMembers.groupId, groupId)),
  ]);

  const memberNameMap = new Map(members.map((m) => [m.id, m.displayName]));

  return c.json(
    {
      settlements: rows.map((st) => ({
        settlement: serializeSettlement(st),
        fromDisplayName: memberNameMap.get(st.fromMemberId) ?? 'Anggota',
        toDisplayName: memberNameMap.get(st.toMemberId) ?? 'Anggota',
        viewerRole:
          st.toMemberId === callerMember.id
            ? ('creditor' as const)
            : st.fromMemberId === callerMember.id
              ? ('debtor' as const)
              : ('observer' as const),
      })),
    },
    200
  );
});

const createGroupSettlementRoute = createRoute({
  method: 'post',
  path: '/{id}/settlements',
  tags: ['Settlements'],
  summary: 'Ajukan pelunasan utang grup (status awal pending)',
  security: [{ BearerAuth: [] }],
  request: {
    params: GroupIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateSettlementSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Pengajuan pelunasan dibuat',
      content: {
        'application/json': {
          schema: z.object({ settlement: SettlementDtoSchema }),
        },
      },
    },
    400: {
      description: 'Input tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    403: {
      description: 'Bukan anggota grup',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Grup / anggota / dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupSettlementsRoutes.openapi(createGroupSettlementRoute, async (c) => {
  const userId = c.get('userId');
  const { id: groupId } = c.req.valid('param');
  const body = c.req.valid('json');

  const [group] = await db
    .select({ id: groups.id })
    .from(groups)
    .where(and(eq(groups.id, groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
    .limit(1);

  if (!group) {
    throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
  }

  const [callerMember] = await db
    .select()
    .from(groupMembers)
    .where(
      and(
        eq(groupMembers.groupId, groupId),
        eq(groupMembers.userId, userId),
        eq(groupMembers.isActive, true)
      )
    )
    .limit(1);

  if (!callerMember) {
    throw new AppError(403, 'NotGroupMember', 'Anda bukan anggota aktif dari grup ini.');
  }

  const resolvedFromMemberId = body.fromMemberId ?? callerMember.id;
  if (resolvedFromMemberId === body.toMemberId) {
    throw new AppError(
      400,
      'InvalidSettlementMembers',
      'Pembayar dan penerima pelunasan tidak boleh sama.'
    );
  }

  const members = await db
    .select()
    .from(groupMembers)
    .where(
      and(
        eq(groupMembers.groupId, groupId),
        eq(groupMembers.isActive, true),
        inArray(groupMembers.id, [resolvedFromMemberId, body.toMemberId])
      )
    );

  const fromMember = members.find((m) => m.id === resolvedFromMemberId);
  const toMember = members.find((m) => m.id === body.toMemberId);

  if (!fromMember || !toMember) {
    throw new AppError(
      404,
      'MemberNotFound',
      'Anggota pembayar atau penerima tidak ditemukan di grup ini.'
    );
  }

  if (body.fromWalletId) {
    const [fromWallet] = await db
      .select({ id: wallets.id })
      .from(wallets)
      .where(
        and(
          eq(wallets.id, body.fromWalletId),
          eq(wallets.userId, userId),
          eq(wallets.isArchived, false)
        )
      )
      .limit(1);

    if (!fromWallet) {
      throw new AppError(
        404,
        'WalletNotFound',
        'Dompet pembayar tidak ditemukan atau bukan milik Anda.'
      );
    }
  }

  const [created] = await db
    .insert(settlements)
    .values({
      groupId,
      fromMemberId: fromMember.id,
      toMemberId: toMember.id,
      amountIdr: body.amountIdr,
      fromWalletId: body.fromWalletId ?? null,
      toWalletId: body.toWalletId ?? null,
      status: 'pending',
      note: body.note ?? null,
      ocrExtractedAmountIdr: body.ocrExtractedAmountIdr ?? null,
      ocrRawSnippet: body.ocrRawSnippet ?? null,
      createdByUserId: userId,
    })
    .returning();

  return c.json({ settlement: serializeSettlement(created!) }, 201);
});

// ============================================================================
// Direct settlement routes (/api/v1/settlements/*)
// ============================================================================

export const settlementsRoutes = new OpenAPIHono<AppEnv>();
settlementsRoutes.use('*', requireAuth);

const confirmSettlementRoute = createRoute({
  method: 'patch',
  path: '/{id}/confirm',
  tags: ['Settlements'],
  summary:
    'Konfirmasi pelunasan oleh kreditur (atomic wallet update + alokasi FIFO expense_splits)',
  security: [{ BearerAuth: [] }],
  request: {
    params: z.object({ id: UuidSchema }),
    body: {
      required: false,
      content: {
        'application/json': { schema: ConfirmSettlementSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Pelunasan berhasil dikonfirmasi',
      content: {
        'application/json': {
          schema: z.object({
            settlement: SettlementDtoSchema,
            allocatedSplits: z.array(
              z.object({
                splitId: UuidSchema,
                allocatedAmountIdr: z.number().int().positive(),
                newStatus: z.enum(['partial', 'settled']),
              })
            ),
            unallocatedAmountIdr: z.number().int().min(0),
          }),
        },
      },
    },
    403: {
      description: 'Bukan kreditur sah',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Pelunasan atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    409: {
      description: 'Pelunasan sudah diproses sebelumnya',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

settlementsRoutes.openapi(confirmSettlementRoute, async (c) => {
  const userId = c.get('userId');
  const { id: settlementId } = c.req.valid('param');
  const body = c.req.valid('json') ?? {};

  const result = await confirmSettlement({
    settlementId,
    actorUserId: userId,
    toWalletId: body.toWalletId,
  });

  return c.json(
    {
      settlement: serializeSettlement(result.settlement),
      allocatedSplits: result.allocatedSplits,
      unallocatedAmountIdr: result.unallocatedAmountIdr,
    },
    200
  );
});

const rejectSettlementRoute = createRoute({
  method: 'patch',
  path: '/{id}/reject',
  tags: ['Settlements'],
  summary: 'Tolak pengajuan pelunasan oleh kreditur dengan alasan penolakan (REQ-SET-02)',
  security: [{ BearerAuth: [] }],
  request: {
    params: z.object({ id: UuidSchema }),
    body: {
      required: true,
      content: {
        'application/json': { schema: RejectSettlementSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Pelunasan ditolak oleh kreditur',
      content: {
        'application/json': {
          schema: z.object({ settlement: SettlementDtoSchema }),
        },
      },
    },
    400: {
      description: 'Alasan penolakan tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    403: {
      description: 'Bukan kreditur sah',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Pelunasan tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    409: {
      description: 'Pelunasan sudah diproses sebelumnya',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

settlementsRoutes.openapi(rejectSettlementRoute, async (c) => {
  const userId = c.get('userId');
  const { id: settlementId } = c.req.valid('param');
  const { reason } = c.req.valid('json');

  const rejected = await rejectSettlement({
    settlementId,
    actorUserId: userId,
    reason,
  });

  return c.json({ settlement: serializeSettlement(rejected) }, 200);
});

const matchCandidatesRoute = createRoute({
  method: 'get',
  path: '/match-candidates',
  tags: ['Settlements'],
  summary:
    'Cocokkan nominal hasil OCR Shortcut dengan tagihan pelunasan berstatus pending',
  security: [{ BearerAuth: [] }],
  request: {
    query: MatchCandidatesQuerySchema,
  },
  responses: {
    200: {
      description: 'Daftar kandidat pelunasan pending yang cocok',
      content: {
        'application/json': { schema: MatchCandidatesResponseSchema },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

settlementsRoutes.openapi(matchCandidatesRoute, async (c) => {
  const userId = c.get('userId');
  const { amountIdr, toleranceIdr } = c.req.valid('query');

  const myMemberships = await db
    .select({ id: groupMembers.id, groupId: groupMembers.groupId })
    .from(groupMembers)
    .where(and(eq(groupMembers.userId, userId), eq(groupMembers.isActive, true)));

  if (myMemberships.length === 0) {
    return c.json(
      {
        queriedAmountIdr: amountIdr,
        exactMatches: [],
        nearMatches: [],
      },
      200
    );
  }

  const myMemberIds = myMemberships.map((m) => m.id);
  const myMemberIdSet = new Set(myMemberIds);

  const pendingSettlements = await db
    .select()
    .from(settlements)
    .where(
      and(
        eq(settlements.status, 'pending'),
        or(
          inArray(settlements.toMemberId, myMemberIds),
          inArray(settlements.fromMemberId, myMemberIds)
        )
      )
    )
    .orderBy(desc(settlements.createdAt));

  if (pendingSettlements.length === 0) {
    return c.json(
      {
        queriedAmountIdr: amountIdr,
        exactMatches: [],
        nearMatches: [],
      },
      200
    );
  }

  const groupIds = Array.from(new Set(pendingSettlements.map((s) => s.groupId)));
  const memberIds = Array.from(
    new Set(pendingSettlements.flatMap((s) => [s.fromMemberId, s.toMemberId]))
  );

  const [groupRows, memberRows] = await Promise.all([
    db
      .select({ id: groups.id, name: groups.name })
      .from(groups)
      .where(inArray(groups.id, groupIds)),
    db
      .select({ id: groupMembers.id, displayName: groupMembers.displayName })
      .from(groupMembers)
      .where(inArray(groupMembers.id, memberIds)),
  ]);

  const groupNameMap = new Map(groupRows.map((g) => [g.id, g.name]));
  const memberNameMap = new Map(memberRows.map((m) => [m.id, m.displayName]));

  const exactMatches: Array<{
    settlement: ReturnType<typeof serializeSettlement>;
    groupName: string;
    fromDisplayName: string;
    toDisplayName: string;
    viewerRole: 'creditor' | 'debtor';
    exactMatch: boolean;
    amountDiffIdr: number;
  }> = [];

  const nearMatches: typeof exactMatches = [];

  for (const st of pendingSettlements) {
    const amountDiffIdr = Math.abs(st.amountIdr - amountIdr);
    if (amountDiffIdr > toleranceIdr) continue;

    const item = {
      settlement: serializeSettlement(st),
      groupName: groupNameMap.get(st.groupId) ?? 'Grup Kos',
      fromDisplayName: memberNameMap.get(st.fromMemberId) ?? 'Anggota',
      toDisplayName: memberNameMap.get(st.toMemberId) ?? 'Anggota',
      viewerRole: myMemberIdSet.has(st.toMemberId)
        ? ('creditor' as const)
        : ('debtor' as const),
      exactMatch: amountDiffIdr === 0,
      amountDiffIdr,
    };

    if (item.exactMatch) {
      exactMatches.push(item);
    } else {
      nearMatches.push(item);
    }
  }

  nearMatches.sort((a, b) => a.amountDiffIdr - b.amountDiffIdr);

  return c.json(
    {
      queriedAmountIdr: amountIdr,
      exactMatches,
      nearMatches,
    },
    200
  );
});
