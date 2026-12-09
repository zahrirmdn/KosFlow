import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, eq, isNull, or } from 'drizzle-orm';
import { db } from '../db/index.js';
import { billPayments, categories, recurringBills, wallets } from '../db/schema.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { getBillingCycleRange } from '../lib/date-cycle.js';
import { getUserPaydayDay } from '../services/account.service.js';
import { AppError } from '../services/errors.js';
import {
  computeBillMonthStatus,
  getTodayWib,
  listRecurringBillsForMonth,
  payRecurringBill,
} from '../services/budget.service.js';
import {
  BillsQuerySchema,
  CreateBillSchema,
  PayBillResponseSchema,
  PayBillSchema,
  RecurringBillDtoSchema,
  UpdateBillSchema,
} from '../validators/bills.validator.js';
import { ErrorResponseSchema, UuidSchema } from '../validators/common.validator.js';

export const billsRoutes = new OpenAPIHono<AppEnv>();
billsRoutes.use('*', requireAuth);

const BillIdParamSchema = z.object({
  id: UuidSchema,
});

async function assertCategoryVisible(userId: string, categoryId: string) {
  const [cat] = await db
    .select({ id: categories.id, name: categories.name })
    .from(categories)
    .where(
      and(
        eq(categories.id, categoryId),
        or(isNull(categories.userId), eq(categories.userId, userId))
      )
    )
    .limit(1);

  if (!cat) {
    throw new AppError(404, 'CategoryNotFound', 'Kategori tidak ditemukan.');
  }
  return cat;
}

async function assertWalletOwned(userId: string, walletId: string) {
  const [wallet] = await db
    .select({ id: wallets.id, name: wallets.name })
    .from(wallets)
    .where(
      and(
        eq(wallets.id, walletId),
        eq(wallets.userId, userId),
        eq(wallets.isArchived, false)
      )
    )
    .limit(1);

  if (!wallet) {
    throw new AppError(404, 'WalletNotFound', 'Dompet tidak ditemukan.');
  }
  return wallet;
}

const listBillsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Bills'],
  summary: 'Daftar tagihan & cicilan rutin beserta status pembayaran bulan terpilih',
  security: [{ BearerAuth: [] }],
  request: {
    query: BillsQuerySchema,
  },
  responses: {
    200: {
      description: 'Daftar tagihan rutin',
      content: {
        'application/json': {
          schema: z.object({
            month: z.string(),
            bills: z.array(RecurringBillDtoSchema),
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

billsRoutes.openapi(listBillsRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const data = await listRecurringBillsForMonth(userId, month);
  return c.json(data, 200);
});

const createBillRoute = createRoute({
  method: 'post',
  path: '/',
  tags: ['Bills'],
  summary: 'Tambah tagihan atau cicilan rutin baru',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateBillSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Tagihan rutin berhasil dibuat',
      content: {
        'application/json': {
          schema: z.object({ bill: RecurringBillDtoSchema }),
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
    404: {
      description: 'Kategori atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

billsRoutes.openapi(createBillRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  const category = await assertCategoryVisible(userId, body.categoryId);
  const wallet = body.walletId ? await assertWalletOwned(userId, body.walletId) : null;

  const [created] = await db
    .insert(recurringBills)
    .values({
      userId,
      categoryId: category.id,
      walletId: wallet?.id ?? null,
      title: body.title,
      billType: body.billType,
      amountIdr: body.amountIdr,
      dueDay: body.dueDay,
      isActive: true,
    })
    .returning();

  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth } = getBillingCycleRange(undefined, paydayDay);
  const today = getTodayWib();
  return c.json(
    {
      bill: {
        id: created!.id,
        userId: created!.userId,
        categoryId: created!.categoryId,
        categoryName: category.name,
        walletId: created!.walletId,
        walletName: wallet?.name ?? null,
        title: created!.title,
        billType: created!.billType,
        amountIdr: created!.amountIdr,
        dueDay: created!.dueDay,
        isActive: created!.isActive,
        monthStatus: computeBillMonthStatus({
          dueDay: created!.dueDay,
          monthKey: periodMonth,
          hasPayment: false,
          todayWib: today,
        }),
        payment: null,
        createdAt: created!.createdAt.toISOString(),
        updatedAt: created!.updatedAt.toISOString(),
      },
    },
    201
  );
});

const updateBillRoute = createRoute({
  method: 'patch',
  path: '/{id}',
  tags: ['Bills'],
  summary: 'Perbarui detail tagihan atau cicilan rutin',
  security: [{ BearerAuth: [] }],
  request: {
    params: BillIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: UpdateBillSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Tagihan rutin berhasil diperbarui',
      content: {
        'application/json': {
          schema: z.object({ bill: RecurringBillDtoSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Tagihan, kategori, atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

billsRoutes.openapi(updateBillRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json');

  const [existing] = await db
    .select()
    .from(recurringBills)
    .where(and(eq(recurringBills.id, id), eq(recurringBills.userId, userId)))
    .limit(1);

  if (!existing) {
    throw new AppError(404, 'BillNotFound', 'Tagihan rutin tidak ditemukan.');
  }

  const nextCategoryId = body.categoryId ?? existing.categoryId;
  const category = await assertCategoryVisible(userId, nextCategoryId);

  let nextWalletId = existing.walletId;
  if (body.walletId !== undefined) {
    if (body.walletId === null) {
      nextWalletId = null;
    } else {
      const wallet = await assertWalletOwned(userId, body.walletId);
      nextWalletId = wallet.id;
    }
  }

  const [updated] = await db
    .update(recurringBills)
    .set({
      title: body.title ?? existing.title,
      categoryId: nextCategoryId,
      walletId: nextWalletId,
      billType: body.billType ?? existing.billType,
      amountIdr: body.amountIdr ?? existing.amountIdr,
      dueDay: body.dueDay ?? existing.dueDay,
      isActive: body.isActive ?? existing.isActive,
      updatedAt: new Date(),
    })
    .where(and(eq(recurringBills.id, id), eq(recurringBills.userId, userId)))
    .returning();

  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth } = getBillingCycleRange(undefined, paydayDay);
  const today = getTodayWib();
  const [payment] = await db
    .select()
    .from(billPayments)
    .where(
      and(
        eq(billPayments.recurringBillId, id),
        eq(billPayments.userId, userId),
        eq(billPayments.monthKey, periodMonth)
      )
    )
    .limit(1);

  let walletName: string | null = null;
  if (updated!.walletId) {
    const [w] = await db
      .select({ name: wallets.name })
      .from(wallets)
      .where(and(eq(wallets.id, updated!.walletId), eq(wallets.userId, userId)))
      .limit(1);
    walletName = w?.name ?? null;
  }

  return c.json(
    {
      bill: {
        id: updated!.id,
        userId: updated!.userId,
        categoryId: updated!.categoryId,
        categoryName: category.name,
        walletId: updated!.walletId,
        walletName,
        title: updated!.title,
        billType: updated!.billType,
        amountIdr: updated!.amountIdr,
        dueDay: updated!.dueDay,
        isActive: updated!.isActive,
        monthStatus: computeBillMonthStatus({
          dueDay: updated!.dueDay,
          monthKey: periodMonth,
          hasPayment: Boolean(payment),
          todayWib: today,
        }),
        payment: payment
          ? {
              id: payment.id,
              monthKey: payment.monthKey,
              transactionId: payment.transactionId,
              paidAmountIdr: payment.paidAmountIdr,
              paidAt: payment.paidAt.toISOString(),
            }
          : null,
        createdAt: updated!.createdAt.toISOString(),
        updatedAt: updated!.updatedAt.toISOString(),
      },
    },
    200
  );
});

const deleteBillRoute = createRoute({
  method: 'delete',
  path: '/{id}',
  tags: ['Bills'],
  summary: 'Nonaktifkan tagihan rutin (menjaga integritas riwayat pembayaran)',
  security: [{ BearerAuth: [] }],
  request: {
    params: BillIdParamSchema,
  },
  responses: {
    200: {
      description: 'Tagihan dinonaktifkan',
      content: {
        'application/json': {
          schema: z.object({ deleted: z.boolean(), id: UuidSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Tagihan tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

billsRoutes.openapi(deleteBillRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');

  const [updated] = await db
    .update(recurringBills)
    .set({ isActive: false, updatedAt: new Date() })
    .where(and(eq(recurringBills.id, id), eq(recurringBills.userId, userId)))
    .returning({ id: recurringBills.id });

  if (!updated) {
    throw new AppError(404, 'BillNotFound', 'Tagihan rutin tidak ditemukan.');
  }

  return c.json({ deleted: true, id: updated.id }, 200);
});

const payBillRoute = createRoute({
  method: 'post',
  path: '/{id}/pay',
  tags: ['Bills'],
  summary: 'Bayar tagihan rutin secara atomik (anti-double-pay, potong dompet, catat transaksi)',
  security: [{ BearerAuth: [] }],
  request: {
    params: BillIdParamSchema,
    body: {
      required: false,
      content: {
        'application/json': { schema: PayBillSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Tagihan berhasil dibayar',
      content: {
        'application/json': { schema: PayBillResponseSchema },
      },
    },
    400: {
      description: 'Input tidak valid / dompet belum dipilih',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Tagihan atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    409: {
      description: 'Tagihan sudah dibayar di bulan tersebut',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

billsRoutes.openapi(payBillRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json') ?? {};

  const result = await payRecurringBill({
    userId,
    billId: id,
    monthKey: body.monthKey,
    walletId: body.walletId,
    amountIdr: body.amountIdr,
    note: body.note,
  });

  return c.json(
    {
      payment: {
        id: result.payment.id,
        monthKey: result.payment.monthKey,
        transactionId: result.payment.transactionId,
        paidAmountIdr: result.payment.paidAmountIdr,
        paidAt: result.payment.paidAt.toISOString(),
      },
      transaction: {
        id: result.transaction.id,
        userId: result.transaction.userId,
        walletId: result.transaction.walletId,
        toWalletId: result.transaction.toWalletId,
        categoryId: result.transaction.categoryId,
        groupId: result.transaction.groupId,
        type: result.transaction.type,
        totalAmountIdr: result.transaction.totalAmountIdr,
        personalShareIdr: result.transaction.personalShareIdr,
        note: result.transaction.note,
        source: result.transaction.source,
        idempotencyKey: result.transaction.idempotencyKey,
        occurredAt: result.transaction.occurredAt.toISOString(),
        createdAt: result.transaction.createdAt.toISOString(),
      },
      walletBalanceIdr: result.walletBalanceIdr,
    },
    201
  );
});
