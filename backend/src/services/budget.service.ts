import { and, asc, desc, eq, gte, inArray, isNull, lt, or, sql } from 'drizzle-orm';
import { db, type DbTransaction } from '../db/index.js';
import {
  billPayments,
  categories,
  categoryBudgets,
  recurringBills,
  settlements,
  transactions,
  wallets,
} from '../db/schema.js';
import { getBillingCycleRange } from '../lib/date-cycle.js';
import { getUserPaydayDay } from './account.service.js';
import { AppError } from './errors.js';

export type CategoryBucket = 'income' | 'expense' | 'bill' | 'debt' | 'savings';
export type BudgetStatus = 'on_track' | 'over_budget';
export type RecurringBillMonthStatus = 'paid' | 'unpaid' | 'overdue';

export const ALL_CATEGORY_BUCKETS: CategoryBucket[] = [
  'income',
  'expense',
  'bill',
  'debt',
  'savings',
];

const EXPENDITURE_BUCKETS: ReadonlySet<CategoryBucket> = new Set([
  'expense',
  'bill',
  'debt',
  'savings',
]);

export const PERSONAL_BURDEN_BUCKETS: ReadonlySet<CategoryBucket> = new Set([
  'expense',
  'bill',
  'debt',
]);

// ============================================================================
// Pure Date / WIB Month Helpers
// ============================================================================

export function getMonthRangeWib(monthParam?: string): {
  periodMonth: string;
  start: Date;
  end: Date;
} {
  const periodMonth =
    monthParam ??
    new Date(Date.now() + 7 * 60 * 60 * 1000).toISOString().slice(0, 7);

  const [yearStr, monthStr] = periodMonth.split('-');
  const year = Number(yearStr);
  const month = Number(monthStr);

  const start = new Date(`${periodMonth}-01T00:00:00+07:00`);
  const nextYear = month === 12 ? year + 1 : year;
  const nextMonth = month === 12 ? 1 : month + 1;
  const nextMonthStr = `${nextYear}-${String(nextMonth).padStart(2, '0')}`;
  const end = new Date(`${nextMonthStr}-01T00:00:00+07:00`);

  return { periodMonth, start, end };
}

export function getTodayWib(now: Date = new Date()): { monthKey: string; day: number } {
  const wibIso = new Date(now.getTime() + 7 * 60 * 60 * 1000).toISOString();
  return {
    monthKey: wibIso.slice(0, 7),
    day: Number(wibIso.slice(8, 10)),
  };
}

export function daysInMonth(monthKey: string): number {
  const [y, m] = monthKey.split('-').map(Number);
  return new Date(Date.UTC(y!, m!, 0)).getUTCDate();
}

// ============================================================================
// Pure Integer-Safe Calculations (Zero Floating Point for Rupiah)
// ============================================================================

export interface RolloverTransactionInput {
  type: 'income' | 'expense' | 'transfer' | 'group_split';
  totalAmountIdr: number;
}

export interface RolloverSettlementInput {
  amountIdr: number;
  fromWalletId: string | null;
  toWalletId: string | null;
}

export interface HistoricalRolloverTransactionInput {
  type: 'income' | 'expense' | 'transfer' | 'group_split';
  totalAmountIdr: number;
  personalShareIdr: number;
}

export function computeRolloverBalanceIdr(input: {
  manualRolloverBalanceIdr?: number | null;
  historicalTransactionsBeforeStart: HistoricalRolloverTransactionInput[];
}): number {
  if (input.manualRolloverBalanceIdr !== undefined && input.manualRolloverBalanceIdr !== null) {
    return input.manualRolloverBalanceIdr;
  }

  let netCashflow = 0;
  for (const tx of input.historicalTransactionsBeforeStart) {
    if (tx.type === 'transfer') continue;

    if (tx.type === 'income') {
      netCashflow += tx.totalAmountIdr;
    } else if (tx.type === 'expense' || tx.type === 'group_split') {
      netCashflow -= tx.personalShareIdr;
    }
  }

  return netCashflow;
}

export interface CategoryInput {
  id: string;
  name: string;
  type: 'income' | 'expense';
  bucket: CategoryBucket;
  icon: string;
  colorHex: string;
}

export interface BudgetTransactionInput {
  type: 'income' | 'expense' | 'transfer' | 'group_split';
  categoryId: string | null;
  totalAmountIdr: number;
  personalShareIdr: number;
}

export interface BucketSummaryItem {
  bucket: CategoryBucket;
  expectedIdr: number;
  actualIdr: number;
  remainingIdr: number;
  status: BudgetStatus;
}

export interface CategoryBudgetBreakdownItem {
  categoryId: string;
  categoryName: string;
  bucket: CategoryBucket;
  type: 'income' | 'expense';
  icon: string;
  colorHex: string;
  expectedIdr: number;
  actualIdr: number;
  remainingIdr: number;
  status: BudgetStatus;
}

export interface FiveBucketSummaryResult {
  month: string;
  rolloverBalanceIdr: number;
  totalExpectedExpenseIdr: number;
  totalActualExpenseIdr: number;
  totalRemainingExpenseIdr: number;
  personalBurdenLimitIdr: number;
  personalBurdenActualIdr: number;
  status: BudgetStatus;
  buckets: BucketSummaryItem[];
  categories: CategoryBudgetBreakdownItem[];
}

export function resolveBudgetStatus(
  bucket: CategoryBucket,
  expectedIdr: number,
  actualIdr: number
): BudgetStatus {
  if (bucket === 'income') {
    return 'on_track';
  }
  return expectedIdr > 0 && actualIdr > expectedIdr ? 'over_budget' : 'on_track';
}

export function computeFiveBucketSummary(input: {
  month: string;
  rolloverBalanceIdr: number;
  categories: CategoryInput[];
  expectedByCategoryId: Map<string, number>;
  transactionsInMonth: BudgetTransactionInput[];
}): FiveBucketSummaryResult {
  const actualByCategoryId = new Map<string, number>();
  let uncategorizedExpenseActualIdr = 0;
  let uncategorizedIncomeActualIdr = 0;

  for (const tx of input.transactionsInMonth) {
    if (tx.type === 'transfer') continue;

    if (tx.type === 'income') {
      if (tx.categoryId) {
        actualByCategoryId.set(
          tx.categoryId,
          (actualByCategoryId.get(tx.categoryId) ?? 0) + tx.totalAmountIdr
        );
      } else {
        uncategorizedIncomeActualIdr += tx.totalAmountIdr;
      }
      continue;
    }

    // For `expense` and `group_split`, ALWAYS use personalShareIdr so talangan doesn't inflate personal budget
    if (tx.personalShareIdr <= 0) continue;

    if (tx.categoryId) {
      actualByCategoryId.set(
        tx.categoryId,
        (actualByCategoryId.get(tx.categoryId) ?? 0) + tx.personalShareIdr
      );
    } else {
      uncategorizedExpenseActualIdr += tx.personalShareIdr;
    }
  }

  const bucketExpected = new Map<CategoryBucket, number>(
    ALL_CATEGORY_BUCKETS.map((b) => [b, 0])
  );
  const bucketActual = new Map<CategoryBucket, number>(
    ALL_CATEGORY_BUCKETS.map((b) => [b, 0])
  );

  const categoryBreakdown: CategoryBudgetBreakdownItem[] = input.categories.map((cat) => {
    const expectedIdr = input.expectedByCategoryId.get(cat.id) ?? 0;
    const actualIdr = actualByCategoryId.get(cat.id) ?? 0;
    const remainingIdr = expectedIdr - actualIdr;

    bucketExpected.set(cat.bucket, (bucketExpected.get(cat.bucket) ?? 0) + expectedIdr);
    bucketActual.set(cat.bucket, (bucketActual.get(cat.bucket) ?? 0) + actualIdr);

    return {
      categoryId: cat.id,
      categoryName: cat.name,
      bucket: cat.bucket,
      type: cat.type,
      icon: cat.icon,
      colorHex: cat.colorHex,
      expectedIdr,
      actualIdr,
      remainingIdr,
      status: resolveBudgetStatus(cat.bucket, expectedIdr, actualIdr),
    };
  });

  // Ensure uncategorized transactions still reflect accurately in their default bucket totals
  bucketActual.set('expense', (bucketActual.get('expense') ?? 0) + uncategorizedExpenseActualIdr);
  bucketActual.set('income', (bucketActual.get('income') ?? 0) + uncategorizedIncomeActualIdr);

  const buckets: BucketSummaryItem[] = ALL_CATEGORY_BUCKETS.map((bucket) => {
    const expectedIdr = bucketExpected.get(bucket) ?? 0;
    const actualIdr = bucketActual.get(bucket) ?? 0;
    return {
      bucket,
      expectedIdr,
      actualIdr,
      remainingIdr: expectedIdr - actualIdr,
      status: resolveBudgetStatus(bucket, expectedIdr, actualIdr),
    };
  });

  let totalExpectedExpenseIdr = 0;
  let totalActualExpenseIdr = 0;
  let personalBurdenLimitIdr = 0;
  let personalBurdenActualIdr = 0;
  for (const b of buckets) {
    if (EXPENDITURE_BUCKETS.has(b.bucket)) {
      totalExpectedExpenseIdr += b.expectedIdr;
      totalActualExpenseIdr += b.actualIdr;
    }
    if (PERSONAL_BURDEN_BUCKETS.has(b.bucket)) {
      personalBurdenLimitIdr += b.expectedIdr;
      personalBurdenActualIdr += b.actualIdr;
    }
  }

  return {
    month: input.month,
    rolloverBalanceIdr: input.rolloverBalanceIdr,
    totalExpectedExpenseIdr,
    totalActualExpenseIdr,
    totalRemainingExpenseIdr: totalExpectedExpenseIdr - totalActualExpenseIdr,
    personalBurdenLimitIdr,
    personalBurdenActualIdr,
    status:
      totalExpectedExpenseIdr > 0 && totalActualExpenseIdr > totalExpectedExpenseIdr
        ? 'over_budget'
        : 'on_track',
    buckets,
    categories: categoryBreakdown,
  };
}

export interface TopSpendingCategoryItem {
  categoryId: string | null;
  categoryName: string;
  bucket: CategoryBucket;
  icon: string;
  colorHex: string;
  totalIdr: number;
  percentageBps: number;
}

export function computeMonthlyAnalytics(input: {
  month: string;
  categories: CategoryInput[];
  transactionsInMonth: BudgetTransactionInput[];
}): {
  month: string;
  totalSpendingIdr: number;
  categories: TopSpendingCategoryItem[];
} {
  const categoryById = new Map(input.categories.map((c) => [c.id, c]));
  const totalsByKey = new Map<string, number>();
  let totalSpendingIdr = 0;

  for (const tx of input.transactionsInMonth) {
    if (tx.type !== 'expense' && tx.type !== 'group_split') continue;
    if (tx.personalShareIdr <= 0) continue;

    const key = tx.categoryId && categoryById.has(tx.categoryId) ? tx.categoryId : '__uncategorized__';
    totalsByKey.set(key, (totalsByKey.get(key) ?? 0) + tx.personalShareIdr);
    totalSpendingIdr += tx.personalShareIdr;
  }

  const items: TopSpendingCategoryItem[] = Array.from(totalsByKey.entries())
    .map(([key, totalIdr]) => {
      const cat = key === '__uncategorized__' ? null : categoryById.get(key) ?? null;
      const percentageBps =
        totalSpendingIdr > 0 ? Math.floor((totalIdr * 10_000) / totalSpendingIdr) : 0;

      return {
        categoryId: cat ? cat.id : null,
        categoryName: cat ? cat.name : 'Tanpa Kategori',
        bucket: cat ? cat.bucket : 'expense',
        icon: cat ? cat.icon : 'ellipsis.circle.fill',
        colorHex: cat ? cat.colorHex : '#64748B',
        totalIdr,
        percentageBps,
      };
    })
    .sort((a, b) => b.totalIdr - a.totalIdr || a.categoryName.localeCompare(b.categoryName));

  return {
    month: input.month,
    totalSpendingIdr,
    categories: items,
  };
}

export function computeBillMonthStatus(input: {
  dueDay: number;
  monthKey: string;
  hasPayment: boolean;
  todayWib?: { monthKey: string; day: number };
}): RecurringBillMonthStatus {
  if (input.hasPayment) return 'paid';
  const today = input.todayWib ?? getTodayWib();
  if (input.monthKey < today.monthKey) return 'overdue';
  if (input.monthKey > today.monthKey) return 'unpaid';

  const effectiveDueDay = Math.min(input.dueDay, daysInMonth(input.monthKey));
  return today.day > effectiveDueDay ? 'overdue' : 'unpaid';
}

export function assertBillPayableForMonth(hasExistingPayment: boolean): void {
  if (hasExistingPayment) {
    throw new AppError(
      409,
      'BillAlreadyPaid',
      'Tagihan ini sudah dibayar pada bulan yang dipilih.'
    );
  }
}

// ============================================================================
// Database Queries & ACID Mutations
// ============================================================================

export async function getUserVisibleCategories(userId: string): Promise<CategoryInput[]> {
  const rows = await db
    .select({
      id: categories.id,
      name: categories.name,
      type: categories.type,
      bucket: categories.bucket,
      icon: categories.icon,
      colorHex: categories.colorHex,
    })
    .from(categories)
    .where(or(isNull(categories.userId), eq(categories.userId, userId)))
    .orderBy(asc(categories.createdAt), asc(categories.name));

  return rows;
}

export async function getPersonalBurdenForCycle(
  userId: string,
  periodMonth: string,
  start: Date,
  end: Date
): Promise<{ monthlyBudgetLimitIdr: number; monthlyPersonalBurdenActualIdr: number }> {
  const [visibleCategories, budgetRows, txsInMonth] = await Promise.all([
    getUserVisibleCategories(userId),
    db
      .select({
        categoryId: categoryBudgets.categoryId,
        expectedAmountIdr: categoryBudgets.expectedAmountIdr,
      })
      .from(categoryBudgets)
      .where(and(eq(categoryBudgets.userId, userId), eq(categoryBudgets.monthKey, periodMonth))),
    db
      .select({
        type: transactions.type,
        categoryId: transactions.categoryId,
        totalAmountIdr: transactions.totalAmountIdr,
        personalShareIdr: transactions.personalShareIdr,
      })
      .from(transactions)
      .where(
        and(
          eq(transactions.userId, userId),
          inArray(transactions.type, ['expense', 'group_split']),
          gte(transactions.occurredAt, start),
          lt(transactions.occurredAt, end),
          isNull(transactions.deletedAt)
        )
      ),
  ]);

  const summary = computeFiveBucketSummary({
    month: periodMonth,
    rolloverBalanceIdr: 0,
    categories: visibleCategories,
    expectedByCategoryId: new Map(budgetRows.map((b) => [b.categoryId, b.expectedAmountIdr])),
    transactionsInMonth: txsInMonth,
  });

  return {
    monthlyBudgetLimitIdr: summary.personalBurdenLimitIdr,
    monthlyPersonalBurdenActualIdr: summary.personalBurdenActualIdr,
  };
}

export async function getMonthlyBudgetsSummary(
  userId: string,
  monthParam?: string
): Promise<FiveBucketSummaryResult> {
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth, start, end } = getBillingCycleRange(monthParam, paydayDay);

  const [visibleCategories, budgetRows, txsInMonth, historicalTxsBeforeStart] =
    await Promise.all([
      getUserVisibleCategories(userId),
      db
        .select({
          categoryId: categoryBudgets.categoryId,
          expectedAmountIdr: categoryBudgets.expectedAmountIdr,
        })
        .from(categoryBudgets)
        .where(and(eq(categoryBudgets.userId, userId), eq(categoryBudgets.monthKey, periodMonth))),
      db
        .select({
          type: transactions.type,
          categoryId: transactions.categoryId,
          totalAmountIdr: transactions.totalAmountIdr,
          personalShareIdr: transactions.personalShareIdr,
        })
        .from(transactions)
        .where(
          and(
            eq(transactions.userId, userId),
            gte(transactions.occurredAt, start),
            lt(transactions.occurredAt, end),
            isNull(transactions.deletedAt)
          )
        ),
      db
        .select({
          type: transactions.type,
          totalAmountIdr: transactions.totalAmountIdr,
          personalShareIdr: transactions.personalShareIdr,
        })
        .from(transactions)
        .where(
          and(
            eq(transactions.userId, userId),
            lt(transactions.occurredAt, start),
            isNull(transactions.deletedAt)
          )
        ),
    ]);

  const rolloverBalanceIdr = computeRolloverBalanceIdr({
    historicalTransactionsBeforeStart: historicalTxsBeforeStart,
  });

  const expectedByCategoryId = new Map(
    budgetRows.map((b) => [b.categoryId, b.expectedAmountIdr])
  );

  return computeFiveBucketSummary({
    month: periodMonth,
    rolloverBalanceIdr,
    categories: visibleCategories,
    expectedByCategoryId,
    transactionsInMonth: txsInMonth,
  });
}

export async function upsertMonthlyBudgets(
  userId: string,
  monthKey: string,
  items: Array<{ categoryId: string; expectedAmountIdr: number }>
): Promise<FiveBucketSummaryResult> {
  const categoryIds = Array.from(new Set(items.map((i) => i.categoryId)));
  const validCategories = await db
    .select({ id: categories.id })
    .from(categories)
    .where(
      and(
        inArray(categories.id, categoryIds),
        or(isNull(categories.userId), eq(categories.userId, userId))
      )
    );

  if (validCategories.length !== categoryIds.length) {
    throw new AppError(404, 'CategoryNotFound', 'Salah satu kategori tidak ditemukan.');
  }

  const now = new Date();
  await db.transaction(async (tx) => {
    for (const item of items) {
      await tx
        .insert(categoryBudgets)
        .values({
          userId,
          categoryId: item.categoryId,
          monthKey,
          expectedAmountIdr: item.expectedAmountIdr,
          createdAt: now,
          updatedAt: now,
        })
        .onConflictDoUpdate({
          target: [categoryBudgets.userId, categoryBudgets.categoryId, categoryBudgets.monthKey],
          set: {
            expectedAmountIdr: item.expectedAmountIdr,
            updatedAt: now,
          },
        });
    }
  });

  return getMonthlyBudgetsSummary(userId, monthKey);
}

export async function getMonthlyTopSpendingAnalytics(userId: string, monthParam?: string) {
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth, start, end } = getBillingCycleRange(monthParam, paydayDay);

  const [visibleCategories, txsInMonth] = await Promise.all([
    getUserVisibleCategories(userId),
    db
      .select({
        type: transactions.type,
        categoryId: transactions.categoryId,
        totalAmountIdr: transactions.totalAmountIdr,
        personalShareIdr: transactions.personalShareIdr,
      })
      .from(transactions)
      .where(
        and(
          eq(transactions.userId, userId),
          inArray(transactions.type, ['expense', 'group_split']),
          gte(transactions.occurredAt, start),
          lt(transactions.occurredAt, end),
          isNull(transactions.deletedAt)
        )
      ),
  ]);

  return computeMonthlyAnalytics({
    month: periodMonth,
    categories: visibleCategories,
    transactionsInMonth: txsInMonth,
  });
}

export async function listRecurringBillsForMonth(userId: string, monthParam?: string) {
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth } = getBillingCycleRange(monthParam, paydayDay);

  const [bills, payments, userWallets, visibleCategories] = await Promise.all([
    db
      .select()
      .from(recurringBills)
      .where(and(eq(recurringBills.userId, userId), eq(recurringBills.isActive, true)))
      .orderBy(asc(recurringBills.dueDay), asc(recurringBills.title)),
    db
      .select()
      .from(billPayments)
      .where(and(eq(billPayments.userId, userId), eq(billPayments.monthKey, periodMonth))),
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.userId, userId)),
    getUserVisibleCategories(userId),
  ]);

  const paymentByBillId = new Map(payments.map((p) => [p.recurringBillId, p]));
  const walletNameById = new Map(userWallets.map((w) => [w.id, w.name]));
  const categoryNameById = new Map(visibleCategories.map((c) => [c.id, c.name]));
  const todayWib = getTodayWib();

  return {
    month: periodMonth,
    bills: bills.map((bill) => {
      const payment = paymentByBillId.get(bill.id) ?? null;
      return {
        id: bill.id,
        userId: bill.userId,
        categoryId: bill.categoryId,
        categoryName: categoryNameById.get(bill.categoryId) ?? 'Lainnya',
        walletId: bill.walletId,
        walletName: bill.walletId ? (walletNameById.get(bill.walletId) ?? null) : null,
        title: bill.title,
        billType: bill.billType,
        amountIdr: bill.amountIdr,
        dueDay: bill.dueDay,
        isActive: bill.isActive,
        monthStatus: computeBillMonthStatus({
          dueDay: bill.dueDay,
          monthKey: periodMonth,
          hasPayment: payment !== null,
          todayWib,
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
        createdAt: bill.createdAt.toISOString(),
        updatedAt: bill.updatedAt.toISOString(),
      };
    }),
  };
}

export async function payRecurringBill(input: {
  userId: string;
  billId: string;
  monthKey?: string;
  walletId?: string;
  amountIdr?: number;
  note?: string;
}) {
  const paydayDay = await getUserPaydayDay(input.userId);
  const targetMonthKey = getBillingCycleRange(input.monthKey, paydayDay).periodMonth;

  try {
    return await db.transaction(async (tx: DbTransaction) => {
      const [bill] = await tx
        .select()
        .from(recurringBills)
        .where(and(eq(recurringBills.id, input.billId), eq(recurringBills.userId, input.userId)))
        .for('update');

      if (!bill) {
        throw new AppError(404, 'BillNotFound', 'Tagihan rutin tidak ditemukan.');
      }

      if (!bill.isActive) {
        throw new AppError(409, 'BillInactive', 'Tagihan rutin sudah dinonaktifkan.');
      }

      const [existingPayment] = await tx
        .select({ id: billPayments.id })
        .from(billPayments)
        .where(
          and(
            eq(billPayments.recurringBillId, bill.id),
            eq(billPayments.monthKey, targetMonthKey)
          )
        )
        .limit(1);

      assertBillPayableForMonth(Boolean(existingPayment));

      let resolvedWalletId = input.walletId ?? bill.walletId ?? undefined;
      if (!resolvedWalletId) {
        const [defaultWallet] = await tx
          .select({ id: wallets.id })
          .from(wallets)
          .where(
            and(
              eq(wallets.userId, input.userId),
              eq(wallets.isDefault, true),
              eq(wallets.isArchived, false)
            )
          )
          .limit(1);
        resolvedWalletId = defaultWallet?.id;
      }

      if (!resolvedWalletId) {
        throw new AppError(
          400,
          'WalletRequired',
          'Pilih dompet pembayar atau atur dompet default terlebih dahulu.'
        );
      }

      const [lockedWallet] = await tx
        .select()
        .from(wallets)
        .where(
          and(
            eq(wallets.id, resolvedWalletId),
            eq(wallets.userId, input.userId),
            eq(wallets.isArchived, false)
          )
        )
        .for('update');

      if (!lockedWallet) {
        throw new AppError(404, 'WalletNotFound', 'Dompet pembayar tidak ditemukan.');
      }

      const paidAmountIdr = input.amountIdr ?? bill.amountIdr;
      if (!Number.isSafeInteger(paidAmountIdr) || paidAmountIdr <= 0) {
        throw new AppError(400, 'InvalidAmount', 'Nominal pembayaran wajib bilangan bulat positif.');
      }

      const now = new Date();
      const [updatedWallet] = await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} - ${paidAmountIdr}`,
          updatedAt: now,
        })
        .where(eq(wallets.id, lockedWallet.id))
        .returning({ balanceIdr: wallets.balanceIdr });

      const [createdTx] = await tx
        .insert(transactions)
        .values({
          userId: input.userId,
          walletId: lockedWallet.id,
          toWalletId: null,
          categoryId: bill.categoryId,
          groupId: null,
          type: 'expense',
          totalAmountIdr: paidAmountIdr,
          personalShareIdr: paidAmountIdr,
          note: input.note?.trim() || `Pembayaran Tagihan: ${bill.title}`,
          source: 'app',
          idempotencyKey: null,
          occurredAt: now,
        })
        .returning();

      const [createdPayment] = await tx
        .insert(billPayments)
        .values({
          recurringBillId: bill.id,
          userId: input.userId,
          monthKey: targetMonthKey,
          transactionId: createdTx!.id,
          paidAmountIdr,
          paidAt: now,
        })
        .returning();

      return {
        payment: createdPayment!,
        transaction: createdTx!,
        walletBalanceIdr: updatedWallet!.balanceIdr,
      };
    });
  } catch (err: unknown) {
    if (
      err instanceof Error &&
      'code' in err &&
      (err as { code?: string }).code === '23505'
    ) {
      throw new AppError(
        409,
        'BillAlreadyPaid',
        'Tagihan ini sudah dibayar pada bulan yang dipilih.'
      );
    }
    throw err;
  }
}
