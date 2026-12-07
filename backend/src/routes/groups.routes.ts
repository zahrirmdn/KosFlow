import crypto from 'node:crypto';
import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, desc, eq, inArray } from 'drizzle-orm';
import { db } from '../db/index.js';
import { groupMembers, groups, users } from '../db/schema.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { groupJoinRateLimiter } from '../middleware/rate-limit.js';
import { AppError } from '../services/errors.js';
import {
  getSimplifiedGroupDebts,
  softLeaveGroup,
} from '../services/expense.service.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';
import {
  AddGuestMemberSchema,
  CreateGroupSchema,
  GroupBalancesResponseSchema,
  GroupDtoSchema,
  GroupIdParamSchema,
  GroupMemberDtoSchema,
  JoinGroupSchema,
} from '../validators/groups.validator.js';

const INVITE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function generateInviteCode(length = 6): string {
  const bytes = crypto.randomBytes(length);
  let code = '';
  for (let i = 0; i < length; i++) {
    code += INVITE_ALPHABET[bytes[i]! % INVITE_ALPHABET.length];
  }
  return code;
}

function serializeGroup(group: typeof groups.$inferSelect) {
  return {
    id: group.id,
    name: group.name,
    description: group.description,
    inviteCode: group.inviteCode,
    createdByUserId: group.createdByUserId,
    isArchived: group.isArchived,
    createdAt: group.createdAt.toISOString(),
  };
}

function serializeMember(member: typeof groupMembers.$inferSelect) {
  return {
    id: member.id,
    groupId: member.groupId,
    userId: member.userId,
    displayName: member.displayName,
    role: member.role,
    isGuest: member.isGuest,
    isActive: member.isActive,
    joinedAt: member.joinedAt.toISOString(),
    leftAt: member.leftAt ? member.leftAt.toISOString() : null,
  };
}

export const groupsRoutes = new OpenAPIHono<AppEnv>();

groupsRoutes.use('*', requireAuth);
groupsRoutes.use('/join', groupJoinRateLimiter);

const listGroupsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Groups'],
  summary: 'Daftar grup kos aktif yang diikuti user',
  security: [{ BearerAuth: [] }],
  responses: {
    200: {
      description: 'Daftar grup',
      content: {
        'application/json': {
          schema: z.object({ groups: z.array(GroupDtoSchema) }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupsRoutes.openapi(listGroupsRoute, async (c) => {
  const userId = c.get('userId');

  const memberships = await db
    .select({ groupId: groupMembers.groupId })
    .from(groupMembers)
    .where(and(eq(groupMembers.userId, userId), eq(groupMembers.isActive, true)));

  if (memberships.length === 0) {
    return c.json({ groups: [] }, 200);
  }

  const groupIds = memberships.map((m) => m.groupId);
  const rows = await db
    .select()
    .from(groups)
    .where(and(inArray(groups.id, groupIds), eq(groups.isArchived, false)))
    .orderBy(desc(groups.createdAt));

  return c.json({ groups: rows.map(serializeGroup) }, 200);
});

const createGroupRoute = createRoute({
  method: 'post',
  path: '/',
  tags: ['Groups'],
  summary: 'Buat grup kos baru dengan kode undangan 6 karakter unik',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateGroupSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Grup berhasil dibuat',
      content: {
        'application/json': {
          schema: z.object({
            group: GroupDtoSchema,
            membership: GroupMemberDtoSchema,
          }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupsRoutes.openapi(createGroupRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  const [user] = await db
    .select({ name: users.name })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);

  if (!user) {
    throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
  }

  // Generate unique 6-char invite code (retry up to 10 times on collision)
  let inviteCode = generateInviteCode(6);
  for (let attempt = 0; attempt < 10; attempt++) {
    const [collision] = await db
      .select({ id: groups.id })
      .from(groups)
      .where(eq(groups.inviteCode, inviteCode))
      .limit(1);
    if (!collision) break;
    inviteCode = generateInviteCode(6);
  }

  const { group, membership } = await db.transaction(async (tx) => {
    const [createdGroup] = await tx
      .insert(groups)
      .values({
        name: body.name,
        description: body.description ?? null,
        inviteCode,
        createdByUserId: userId,
      })
      .returning();

    const [createdMember] = await tx
      .insert(groupMembers)
      .values({
        groupId: createdGroup!.id,
        userId,
        displayName: body.displayName ?? user.name,
        role: 'admin',
        isGuest: false,
        isActive: true,
      })
      .returning();

    return { group: createdGroup!, membership: createdMember! };
  });

  return c.json(
    {
      group: serializeGroup(group),
      membership: serializeMember(membership),
    },
    201
  );
});

const joinGroupRoute = createRoute({
  method: 'post',
  path: '/join',
  tags: ['Groups'],
  summary: 'Gabung ke grup kos menggunakan kode undangan 6 karakter',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: JoinGroupSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Berhasil bergabung ke grup',
      content: {
        'application/json': {
          schema: z.object({
            group: GroupDtoSchema,
            membership: GroupMemberDtoSchema,
          }),
        },
      },
    },
    404: {
      description: 'Kode undangan tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    409: {
      description: 'Sudah menjadi anggota aktif grup',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    429: {
      description: 'Terlalu banyak permintaan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupsRoutes.openapi(joinGroupRoute, async (c) => {
  const userId = c.get('userId');
  const { inviteCode, displayName } = c.req.valid('json');

  const [group] = await db
    .select()
    .from(groups)
    .where(and(eq(groups.inviteCode, inviteCode), eq(groups.isArchived, false)))
    .limit(1);

  if (!group) {
    throw new AppError(404, 'InvalidInviteCode', 'Kode undangan grup tidak ditemukan.');
  }

  const [existingActive] = await db
    .select()
    .from(groupMembers)
    .where(
      and(
        eq(groupMembers.groupId, group.id),
        eq(groupMembers.userId, userId),
        eq(groupMembers.isActive, true)
      )
    )
    .limit(1);

  if (existingActive) {
    throw new AppError(409, 'AlreadyGroupMember', 'Anda sudah tergabung aktif di grup ini.');
  }

  const [user] = await db
    .select({ name: users.name })
    .from(users)
    .where(eq(users.id, userId))
    .limit(1);

  if (!user) {
    throw new AppError(404, 'UserNotFound', 'Pengguna tidak ditemukan.');
  }

  const [membership] = await db
    .insert(groupMembers)
    .values({
      groupId: group.id,
      userId,
      displayName: displayName ?? user.name,
      role: 'member',
      isGuest: false,
      isActive: true,
    })
    .returning();

  return c.json(
    {
      group: serializeGroup(group),
      membership: serializeMember(membership!),
    },
    201
  );
});

const getGroupBalancesRoute = createRoute({
  method: 'get',
  path: '/{id}/balances',
  tags: ['Groups'],
  summary: 'Lihat net balance anggota dan daftar transfer paling ringkas (Debt Simplification)',
  security: [{ BearerAuth: [] }],
  request: {
    params: GroupIdParamSchema,
  },
  responses: {
    200: {
      description: 'Ringkasan saldo & simplified debts',
      content: {
        'application/json': { schema: GroupBalancesResponseSchema },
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

groupsRoutes.openapi(getGroupBalancesRoute, async (c) => {
  const userId = c.get('userId');
  const { id: groupId } = c.req.valid('param');

  const [group] = await db
    .select({ id: groups.id })
    .from(groups)
    .where(and(eq(groups.id, groupId), eq(groups.isArchived, false)))
    .limit(1);

  if (!group) {
    throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
  }

  const [membership] = await db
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

  if (!membership) {
    throw new AppError(403, 'NotGroupMember', 'Anda bukan anggota aktif dari grup ini.');
  }

  const result = await getSimplifiedGroupDebts(groupId);
  return c.json(result, 200);
});

const softLeaveGroupRoute = createRoute({
  method: 'post',
  path: '/{id}/leave',
  tags: ['Groups'],
  summary: 'Soft-leave grup kos (ditolak jika net balance belum Rp0)',
  security: [{ BearerAuth: [] }],
  request: {
    params: GroupIdParamSchema,
  },
  responses: {
    200: {
      description: 'Berhasil keluar dari grup',
      content: {
        'application/json': {
          schema: z.object({ membership: GroupMemberDtoSchema }),
        },
      },
    },
    404: {
      description: 'Keanggotaan tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    409: {
      description: 'Saldo belum Rp0',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

groupsRoutes.openapi(softLeaveGroupRoute, async (c) => {
  const userId = c.get('userId');
  const { id: groupId } = c.req.valid('param');

  const updated = await softLeaveGroup(groupId, userId);
  return c.json({ membership: serializeMember(updated) }, 200);
});

const addGuestMemberRoute = createRoute({
  method: 'post',
  path: '/{id}/guests',
  tags: ['Groups'],
  summary: 'Tambahkan Guest Member (tanpa akun) ke dalam grup kos',
  security: [{ BearerAuth: [] }],
  request: {
    params: GroupIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: AddGuestMemberSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Guest member berhasil ditambahkan',
      content: {
        'application/json': {
          schema: z.object({ membership: GroupMemberDtoSchema }),
        },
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

groupsRoutes.openapi(addGuestMemberRoute, async (c) => {
  const userId = c.get('userId');
  const { id: groupId } = c.req.valid('param');
  const { displayName } = c.req.valid('json');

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

  const [guest] = await db
    .insert(groupMembers)
    .values({
      groupId,
      userId: null,
      displayName,
      role: 'member',
      isGuest: true,
      isActive: true,
    })
    .returning();

  return c.json({ membership: serializeMember(guest!) }, 201);
});
