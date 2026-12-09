import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, desc, eq, gte, inArray, isNull, lt, or, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import { categories, groupMembers, transactions, wallets } from '../db/schema.js';
import { formatTransactionsCsv } from '../lib/csv.js';
import { getBillingCycleRange } from '../lib/date-cycle.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { getUserPaydayDay } from '../services/account.service.js';
import { AppError } from '../services/errors.js';
import {
  createGroupSplitExpense,
  getSimplifiedGroupDebts,
  getTransactionDetail,
} from '../services/expense.service.js';
import { ErrorResponseSchema, SignedIdrSchema } from '../validators/common.validator.js';
import {
  CreateTransactionSchema,
  DashboardSummaryQuerySchema,
  DashboardSummaryResponseSchema,
  ExpenseSplitDtoSchema,
  ExportTransactionsQuerySchema,
  ImportTransactionsResponseSchema,
  ImportTransactionsSchema,
  ListTransactionsQuerySchema,
  TransactionDetailResponseSchema,
  TransactionDtoSchema,
  TransactionIdParamSchema,
} from '../validators/transactions.validator.js';

function serializeTransaction(row: typeof transactions.$inferSelect) {
  return {
    id: row.id,
    userId: row.userId,
    walletId: row.walletId,
    toWalletId: row.toWalletId,
    categoryId: row.categoryId,
    groupId: row.groupId,
    type: row.type,
    totalAmountIdr: row.totalAmountIdr,
    personalShareIdr: row.personalShareIdr,
    note: row.note,
    receiptUrl: row.receiptUrl ?? null,
    source: row.source,
    idempotencyKey: row.idempotencyKey,
    occurredAt: row.occurredAt.toISOString(),
    createdAt: row.createdAt.toISOString(),
  };
}

function parseImportedOccurredAt(raw: string): Date {
  const trimmed = raw.trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    return new Date(`${trimmed}T12:00:00+07:00`);
  }
  const parsed = new Date(trimmed);
  if (Number.isNaN(parsed.getTime())) {
    throw new AppError(400, 'InvalidCsvDate', `Format tanggal transaksi tidak valid: ${raw}`);
  }
  return parsed;
}

export const transactionsRoutes = new OpenAPIHono<AppEnv>();
transactionsRoutes.use('*', requireAuth);

const listTransactionsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Transactions'],
  summary: 'Daftar transaksi user (pribadi, transfer, dan patungan)',
  security: [{ BearerAuth: [] }],
  request: {
    query: ListTransactionsQuerySchema,
  },
  responses: {
    200: {
      description: 'Daftar transaksi',
      content: {
        'application/json': {
          schema: z.object({ transactions: z.array(TransactionDtoSchema) }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

transactionsRoutes.openapi(listTransactionsRoute, async (c) => {
  const userId = c.get('userId');
  const query = c.req.valid('query');

  if (query.groupId) {
    const [membership] = await db
      .select({ id: groupMembers.id })
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, query.groupId),
          eq(groupMembers.userId, userId),
          eq(groupMembers.isActive, true)
        )
      )
      .limit(1);

    if (!membership) {
      throw new AppError(403, 'NotGroupMember', 'Anda bukan anggota aktif dari grup ini.');
    }

    const groupConditions = [eq(transactions.groupId, query.groupId)];
    if (query.type) groupConditions.push(eq(transactions.type, query.type));
    if (query.walletId) groupConditions.push(eq(transactions.walletId, query.walletId));

    const groupRows = await db
      .select()
      .from(transactions)
      .where(and(...groupConditions))
      .orderBy(desc(transactions.occurredAt), desc(transactions.createdAt))
      .limit(query.limit)
      .offset(query.offset);

    return c.json({ transactions: groupRows.map(serializeTransaction) }, 200);
  }

  const conditions = [eq(transactions.userId, userId)];
  if (query.type) conditions.push(eq(transactions.type, query.type));
  if (query.walletId) conditions.push(eq(transactions.walletId, query.walletId));

  const rows = await db
    .select()
    .from(transactions)
    .where(and(...conditions))
    .orderBy(desc(transactions.occurredAt), desc(transactions.createdAt))
    .limit(query.limit)
    .offset(query.offset);

  return c.json({ transactions: rows.map(serializeTransaction) }, 200);
});

const createTransactionRoute = createRoute({
  method: 'post',
  path: '/',
  tags: ['Transactions'],
  summary:
    'Catat transaksi pribadi, transfer antar dompet, patungan grup, atau input dari Apple Shortcuts',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateTransactionSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Transaksi berhasil dicatat',
      content: {
        'application/json': {
          schema: z.object({
            transaction: TransactionDtoSchema,
            splits: z.array(ExpenseSplitDtoSchema),
            walletBalanceIdr: SignedIdrSchema,
            idempotentReplay: z.boolean(),
          }),
        },
      },
    },
    400: {
      description: 'Input tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    403: {
      description: 'Forbidden',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Dompet / grup / kategori tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

transactionsRoutes.openapi(createTransactionRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  // Resolve walletId (supports Apple Shortcuts `useDefaultWallet: true`)
  let resolvedWalletId = body.walletId;
  if (!resolvedWalletId && body.useDefaultWallet) {
    const [defaultWallet] = await db
      .select({ id: wallets.id })
      .from(wallets)
      .where(
        and(
          eq(wallets.userId, userId),
          eq(wallets.isDefault, true),
          eq(wallets.isArchived, false)
        )
      )
      .limit(1);

    if (!defaultWallet) {
      throw new AppError(
        404,
        'DefaultWalletNotFound',
        'Dompet default belum diatur. Silakan tandai salah satu dompet sebagai default.'
      );
    }
    resolvedWalletId = defaultWallet.id;
  }

  if (!resolvedWalletId) {
    throw new AppError(400, 'WalletRequired', 'walletId wajib diisi.');
  }

  const occurredAt = body.occurredAt ? new Date(body.occurredAt) : new Date();

  // Delegate atomic group split expense to expense.service
  if (body.type === 'group_split') {
    const result =
      body.splitMethod === 'equal'
        ? await createGroupSplitExpense({
            userId,
            groupId: body.groupId!,
            walletId: resolvedWalletId,
            categoryId: body.categoryId ?? null,
            totalAmountIdr: body.totalAmountIdr,
            note: body.note ?? null,
            receiptUrl: body.receiptUrl ?? null,
            source: body.source,
            idempotencyKey: body.idempotencyKey ?? null,
            occurredAt,
            splitMethod: 'equal',
            participantMemberIds: body.participantMemberIds!,
            items: body.items,
          })
        : await createGroupSplitExpense({
            userId,
            groupId: body.groupId!,
            walletId: resolvedWalletId,
            categoryId: body.categoryId ?? null,
            totalAmountIdr: body.totalAmountIdr,
            note: body.note ?? null,
            receiptUrl: body.receiptUrl ?? null,
            source: body.source,
            idempotencyKey: body.idempotencyKey ?? null,
            occurredAt,
            splitMethod: 'exact',
            exactAllocations: body.exactAllocations!,
            items: body.items,
          });

    return c.json(
      {
        transaction: serializeTransaction(result.transaction),
        splits: result.splits.map((s) => ({
          id: s.id,
          transactionId: s.transactionId,
          groupId: s.groupId,
          creditorMemberId: s.creditorMemberId,
          debtorMemberId: s.debtorMemberId,
          owedAmountIdr: s.owedAmountIdr,
          paidAmountIdr: s.paidAmountIdr,
          status: s.status,
        })),
        walletBalanceIdr: result.walletBalanceIdr,
        idempotentReplay: result.idempotentReplay,
      },
      201
    );
  }

  // Personal income, personal expense, or wallet-to-wallet transfer
  const result = await db.transaction(async (tx) => {
    if (body.idempotencyKey) {
      const [existingTx] = await tx
        .select()
        .from(transactions)
        .where(
          and(
            eq(transactions.userId, userId),
            eq(transactions.idempotencyKey, body.idempotencyKey)
          )
        )
        .limit(1);

      if (existingTx) {
        const [currentWallet] = await tx
          .select({ balanceIdr: wallets.balanceIdr })
          .from(wallets)
          .where(eq(wallets.id, existingTx.walletId))
          .limit(1);

        return {
          transaction: existingTx,
          walletBalanceIdr: currentWallet?.balanceIdr ?? 0,
          idempotentReplay: true,
        };
      }
    }

    if (body.categoryId) {
      const [cat] = await tx
        .select({ id: categories.id, userId: categories.userId })
        .from(categories)
        .where(eq(categories.id, body.categoryId))
        .limit(1);

      if (!cat || (cat.userId !== null && cat.userId !== userId)) {
        throw new AppError(404, 'CategoryNotFound', 'Kategori tidak ditemukan.');
      }
    }

    // Lock involved wallet(s) in deterministic UUID order to avoid deadlocks
    const walletIdsToLock =
      body.type === 'transfer' && body.toWalletId
        ? [resolvedWalletId, body.toWalletId].sort()
        : [resolvedWalletId];

    const lockedWallets = await tx
      .select()
      .from(wallets)
      .where(
        and(
          inArray(wallets.id, walletIdsToLock),
          eq(wallets.userId, userId),
          eq(wallets.isArchived, false)
        )
      )
      .for('update');

    const sourceWallet = lockedWallets.find((w) => w.id === resolvedWalletId);
    if (!sourceWallet) {
      throw new AppError(404, 'WalletNotFound', 'Dompet sumber tidak ditemukan.');
    }

    if (body.type === 'transfer') {
      const destWallet = lockedWallets.find((w) => w.id === body.toWalletId);
      if (!destWallet) {
        throw new AppError(404, 'DestinationWalletNotFound', 'Dompet tujuan tidak ditemukan.');
      }

      const [updatedSource] = await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} - ${body.totalAmountIdr}`,
          updatedAt: new Date(),
        })
        .where(eq(wallets.id, sourceWallet.id))
        .returning({ balanceIdr: wallets.balanceIdr });

      await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} + ${body.totalAmountIdr}`,
          updatedAt: new Date(),
        })
        .where(eq(wallets.id, destWallet.id));

      const [createdTx] = await tx
        .insert(transactions)
        .values({
          userId,
          walletId: sourceWallet.id,
          toWalletId: destWallet.id,
          categoryId: null,
          groupId: null,
          type: 'transfer',
          totalAmountIdr: body.totalAmountIdr,
          personalShareIdr: 0,
          note: body.note ?? null,
          source: body.source,
          idempotencyKey: body.idempotencyKey ?? null,
          occurredAt,
        })
        .returning();

      return {
        transaction: createdTx!,
        walletBalanceIdr: updatedSource!.balanceIdr,
        idempotentReplay: false,
      };
    }

    const isIncome = body.type === 'income';
    const [updatedWallet] = await tx
      .update(wallets)
      .set({
        balanceIdr: isIncome
          ? sql`${wallets.balanceIdr} + ${body.totalAmountIdr}`
          : sql`${wallets.balanceIdr} - ${body.totalAmountIdr}`,
        updatedAt: new Date(),
      })
      .where(eq(wallets.id, sourceWallet.id))
      .returning({ balanceIdr: wallets.balanceIdr });

    const [createdTx] = await tx
      .insert(transactions)
      .values({
        userId,
        walletId: sourceWallet.id,
        toWalletId: null,
        categoryId: body.categoryId ?? null,
        groupId: null,
        type: body.type,
        totalAmountIdr: body.totalAmountIdr,
        personalShareIdr: isIncome ? 0 : body.totalAmountIdr,
        note: body.note ?? null,
        receiptUrl: body.receiptUrl ?? null,
        source: body.source,
        idempotencyKey: body.idempotencyKey ?? null,
        occurredAt,
      })
      .returning();

    return {
      transaction: createdTx!,
      walletBalanceIdr: updatedWallet!.balanceIdr,
      idempotentReplay: false,
    };
  });

  return c.json(
    {
      transaction: serializeTransaction(result.transaction),
      splits: [],
      walletBalanceIdr: result.walletBalanceIdr,
      idempotentReplay: result.idempotentReplay,
    },
    201
  );
});

const exportTransactionsRoute = createRoute({
  method: 'get',
  path: '/export',
  tags: ['Transactions'],
  summary: 'Ekspor transaksi periode (siklus gajian) ke CSV dengan proteksi formula injection',
  security: [{ BearerAuth: [] }],
  request: {
    query: ExportTransactionsQuerySchema,
  },
  responses: {
    200: {
      description: 'File CSV transaksi',
      content: {
        'text/csv; charset=utf-8': {
          schema: z.string(),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

transactionsRoutes.openapi(exportTransactionsRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth, start, end } = getBillingCycleRange(month, paydayDay);

  const [txRows, userWallets, visibleCategories] = await Promise.all([
    db
      .select()
      .from(transactions)
      .where(
        and(
          eq(transactions.userId, userId),
          gte(transactions.occurredAt, start),
          lt(transactions.occurredAt, end)
        )
      )
      .orderBy(desc(transactions.occurredAt), desc(transactions.createdAt)),
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.userId, userId)),
    db
      .select({ id: categories.id, name: categories.name })
      .from(categories)
      .where(or(isNull(categories.userId), eq(categories.userId, userId))),
  ]);

  const walletNameById = new Map(userWallets.map((w) => [w.id, w.name]));
  const categoryNameById = new Map(visibleCategories.map((cat) => [cat.id, cat.name]));

  const csvBody = formatTransactionsCsv(
    txRows.map((row) => ({
      date: new Date(row.occurredAt.getTime() + 7 * 60 * 60 * 1000).toISOString().slice(0, 10),
      type: row.type,
      category: row.categoryId ? (categoryNameById.get(row.categoryId) ?? '') : '',
      wallet: walletNameById.get(row.walletId) ?? '',
      totalAmountIdr: row.totalAmountIdr,
      personalShareIdr: row.personalShareIdr,
      note: row.note,
    }))
  );

  return c.body(csvBody, 200, {
    'Content-Type': 'text/csv; charset=utf-8',
    'Content-Disposition': `attachment; filename="kosflow-${periodMonth}.csv"`,
  });
});

const importTransactionsRoute = createRoute({
  method: 'post',
  path: '/import',
  tags: ['Transactions'],
  summary: 'Impor batch transaksi (maks 500 baris) secara atomik ke dompet user',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: { 'application/json': { schema: ImportTransactionsSchema } },
    },
  },
  responses: {
    201: {
      description: 'Transaksi berhasil diimpor',
      content: { 'application/json': { schema: ImportTransactionsResponseSchema } },
    },
    400: {
      description: 'Payload atau dompet tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

transactionsRoutes.openapi(importTransactionsRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  const insertedRows = await db.transaction(async (tx) => {
    const [userWallets, visibleCategories] = await Promise.all([
      tx
        .select()
        .from(wallets)
        .where(and(eq(wallets.userId, userId), eq(wallets.isArchived, false)))
        .for('update'),
      tx
        .select({ id: categories.id, name: categories.name, type: categories.type })
        .from(categories)
        .where(or(isNull(categories.userId), eq(categories.userId, userId))),
    ]);

    if (userWallets.length === 0) {
      throw new AppError(400, 'NoActiveWallet', 'Buat minimal satu dompet aktif sebelum mengimpor transaksi.');
    }

    const walletById = new Map(userWallets.map((w) => [w.id, w]));
    const walletByName = new Map(userWallets.map((w) => [w.name.trim().toLowerCase(), w]));
    const explicitDefaultWallet = body.defaultWalletId ? walletById.get(body.defaultWalletId) : undefined;
    if (body.defaultWalletId && !explicitDefaultWallet) {
      throw new AppError(404, 'WalletNotFound', 'Dompet default impor tidak ditemukan.');
    }
    const fallbackWallet =
      explicitDefaultWallet ?? userWallets.find((w) => w.isDefault) ?? userWallets[0]!;

    const categoryById = new Map(visibleCategories.map((cat) => [cat.id, cat]));
    const categoryByName = new Map(
      visibleCategories.map((cat) => [cat.name.trim().toLowerCase(), cat])
    );

    const deltaByWalletId = new Map<string, number>();
    const valuesToInsert: Array<typeof transactions.$inferInsert> = [];

    for (const row of body.rows) {
      let targetWallet = row.walletId ? walletById.get(row.walletId) : undefined;
      if (!targetWallet && row.walletName) {
        targetWallet = walletByName.get(row.walletName.trim().toLowerCase());
      }
      targetWallet = targetWallet ?? fallbackWallet;

      let resolvedCategoryId: string | null = null;
      if (row.categoryId && categoryById.has(row.categoryId)) {
        resolvedCategoryId = row.categoryId;
      } else if (row.categoryName) {
        const matchedCat = categoryByName.get(row.categoryName.trim().toLowerCase());
        if (matchedCat) {
          resolvedCategoryId = matchedCat.id;
        }
      }

      const occurredAt = parseImportedOccurredAt(row.occurredAt);
      const isIncome = row.type === 'income';
      const currentDelta = deltaByWalletId.get(targetWallet.id) ?? 0;
      deltaByWalletId.set(
        targetWallet.id,
        currentDelta + (isIncome ? row.amountIdr : -row.amountIdr)
      );

      valuesToInsert.push({
        userId,
        walletId: targetWallet.id,
        toWalletId: null,
        categoryId: resolvedCategoryId,
        groupId: null,
        type: row.type,
        totalAmountIdr: row.amountIdr,
        personalShareIdr: isIncome ? 0 : row.amountIdr,
        note: row.note ?? null,
        source: 'app',
        idempotencyKey: null,
        occurredAt,
      });
    }

    for (const [walletId, delta] of deltaByWalletId.entries()) {
      if (delta === 0) continue;
      await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} + ${delta}`,
          updatedAt: new Date(),
        })
        .where(eq(wallets.id, walletId));
    }

    return tx.insert(transactions).values(valuesToInsert).returning();
  });

  return c.json(
    {
      importedCount: insertedRows.length,
      transactions: insertedRows.map(serializeTransaction),
    },
    201
  );
});

const getTransactionDetailRoute = createRoute({
  method: 'get',
  path: '/{id}',
  tags: ['Transactions'],
  summary: 'Detail lengkap transaksi beserta foto struk, rincian item, split peserta, dan rekening tujuan pentalang',
  security: [{ BearerAuth: [] }],
  request: {
    params: TransactionIdParamSchema,
  },
  responses: {
    200: {
      description: 'Detail transaksi',
      content: { 'application/json': { schema: TransactionDetailResponseSchema } },
    },
    403: {
      description: 'Bukan pemilik transaksi atau anggota grup',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Transaksi tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

transactionsRoutes.openapi(getTransactionDetailRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const detail = await getTransactionDetail(id, userId);
  return c.json(detail, 200);
});

// ============================================================================
// Dashboard Summary Route (/api/v1/dashboard/summary)
// ============================================================================

export const dashboardRoutes = new OpenAPIHono<AppEnv>();
dashboardRoutes.use('*', requireAuth);

const dashboardSummaryRoute = createRoute({
  method: 'get',
  path: '/summary',
  tags: ['Dashboard'],
  summary: 'Ringkasan saldo dompet, arus kas bulanan (berbasis personalShareIdr), dan piutang/utang kos',
  security: [{ BearerAuth: [] }],
  request: {
    query: DashboardSummaryQuerySchema,
  },
  responses: {
    200: {
      description: 'Ringkasan dashboard user',
      content: {
        'application/json': { schema: DashboardSummaryResponseSchema },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

dashboardRoutes.openapi(dashboardSummaryRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth, start, end } = getBillingCycleRange(month, paydayDay);

  const [walletAgg] = await db
    .select({
      totalBalance: sql<number>`COALESCE(SUM(${wallets.balanceIdr}), 0)::bigint`,
    })
    .from(wallets)
    .where(and(eq(wallets.userId, userId), eq(wallets.isArchived, false)));

  const [incomeAgg] = await db
    .select({
      totalIncome: sql<number>`COALESCE(SUM(${transactions.totalAmountIdr}), 0)::bigint`,
    })
    .from(transactions)
    .where(
      and(
        eq(transactions.userId, userId),
        eq(transactions.type, 'income'),
        gte(transactions.occurredAt, start),
        lt(transactions.occurredAt, end)
      )
    );

  const [expenseAgg] = await db
    .select({
      totalExpense: sql<number>`COALESCE(SUM(${transactions.personalShareIdr}), 0)::bigint`,
    })
    .from(transactions)
    .where(
      and(
        eq(transactions.userId, userId),
        inArray(transactions.type, ['expense', 'group_split']),
        gte(transactions.occurredAt, start),
        lt(transactions.occurredAt, end)
      )
    );

  // Aggregate net receivable / payable across user's active groups
  const myMemberships = await db
    .select({ groupId: groupMembers.groupId, memberId: groupMembers.id })
    .from(groupMembers)
    .where(and(eq(groupMembers.userId, userId), eq(groupMembers.isActive, true)));

  let totalReceivableIdr = 0;
  let totalPayableIdr = 0;

  for (const membership of myMemberships) {
    const groupDebts = await getSimplifiedGroupDebts(membership.groupId);
    const myNet =
      groupDebts.memberBalances.find((m) => m.memberId === membership.memberId)
        ?.netBalanceIdr ?? 0;

    if (myNet > 0) {
      totalReceivableIdr += myNet;
    } else if (myNet < 0) {
      totalPayableIdr += -myNet;
    }
  }

  const totalWalletBalanceIdr = Number(walletAgg?.totalBalance ?? 0);
  const monthlyIncomeIdr = Number(incomeAgg?.totalIncome ?? 0);
  const monthlyExpenseIdr = Number(expenseAgg?.totalExpense ?? 0);

  return c.json(
    {
      periodMonth,
      totalWalletBalanceIdr,
      monthlyIncomeIdr,
      monthlyExpenseIdr,
      netCashflowIdr: monthlyIncomeIdr - monthlyExpenseIdr,
      totalReceivableIdr,
      totalPayableIdr,
    },
    200
  );
});
