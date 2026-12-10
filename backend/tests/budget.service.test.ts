import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  assertBillPayableForMonth,
  computeBillMonthStatus,
  computeFiveBucketSummary,
  computeMonthlyAnalytics,
  computeRolloverBalanceIdr,
  type CategoryInput,
} from '../src/services/budget.service.js';

const SAMPLE_CATEGORIES: CategoryInput[] = [
  { id: 'cat-income', name: 'Gaji / Uang Saku', type: 'income', bucket: 'income', icon: 'banknote.fill', colorHex: '#22C55E' },
  { id: 'cat-food', name: 'Makan & Minum', type: 'expense', bucket: 'expense', icon: 'fork.knife', colorHex: '#F97316' },
  { id: 'cat-rent', name: 'Sewa & Utilitas Kos', type: 'expense', bucket: 'bill', icon: 'house.fill', colorHex: '#0A84FF' },
  { id: 'cat-debt', name: 'Cicilan / PayLater', type: 'expense', bucket: 'debt', icon: 'creditcard.fill', colorHex: '#EF4444' },
  { id: 'cat-save', name: 'Tabungan Kos', type: 'expense', bucket: 'savings', icon: 'tray.full.fill', colorHex: '#10B981' },
];

describe('computeRolloverBalanceIdr', () => {
  it('mengembalikan 0 untuk akun baru tanpa transaksi historis sebelum awal periode', () => {
    const rollover = computeRolloverBalanceIdr({
      historicalTransactionsBeforeStart: [],
    });

    assert.equal(rollover, 0);
  });

  it('menghitung arus kas bersih historis menggunakan personalShareIdr dan mengabaikan transfer', () => {
    const rollover = computeRolloverBalanceIdr({
      historicalTransactionsBeforeStart: [
        { type: 'income', totalAmountIdr: 2_500_000, personalShareIdr: 0 },
        { type: 'expense', totalAmountIdr: 600_000, personalShareIdr: 600_000 },
        { type: 'group_split', totalAmountIdr: 300_000, personalShareIdr: 100_000 },
        { type: 'transfer', totalAmountIdr: 500_000, personalShareIdr: 0 },
      ],
    });

    assert.equal(rollover, 1_800_000);
  });

  it('menggunakan nominal rollover manual jika disetel', () => {
    const rollover = computeRolloverBalanceIdr({
      manualRolloverBalanceIdr: 450_000,
      historicalTransactionsBeforeStart: [
        { type: 'income', totalAmountIdr: 2_000_000, personalShareIdr: 0 },
      ],
    });

    assert.equal(rollover, 450_000);
  });
});

describe('computeFiveBucketSummary', () => {
  it('menghitung 5 bucket memakai personalShareIdr pada group_split dan memvalidasi status on_track vs over_budget', () => {
    const expectedByCategoryId = new Map<string, number>([
      ['cat-income', 3_000_000],
      ['cat-food', 600_000],
      ['cat-rent', 1_200_000],
      ['cat-debt', 300_000],
      ['cat-save', 400_000],
    ]);

    const summary = computeFiveBucketSummary({
      month: '2026-12',
      rolloverBalanceIdr: 800_000,
      categories: SAMPLE_CATEGORIES,
      expectedByCategoryId,
      transactionsInMonth: [
        { type: 'income', categoryId: 'cat-income', totalAmountIdr: 3_200_000, personalShareIdr: 0 },
        // Talangan makan Rp300.000, porsi pribadi hanya Rp100.000
        { type: 'group_split', categoryId: 'cat-food', totalAmountIdr: 300_000, personalShareIdr: 100_000 },
        // Pengeluaran pribadi makan Rp350.000 -> total aktual makan = Rp450.000 (<= 600.000 -> on_track)
        { type: 'expense', categoryId: 'cat-food', totalAmountIdr: 350_000, personalShareIdr: 350_000 },
        // Bayar sewa tepat Rp1.200.000 -> on_track
        { type: 'expense', categoryId: 'cat-rent', totalAmountIdr: 1_200_000, personalShareIdr: 1_200_000 },
        // Cicilan melebihi target Rp350.000 (> 300.000 -> debt over_budget)
        { type: 'expense', categoryId: 'cat-debt', totalAmountIdr: 350_000, personalShareIdr: 350_000 },
        // Transfer antar dompet tidak boleh masuk pengeluaran
        { type: 'transfer', categoryId: null, totalAmountIdr: 500_000, personalShareIdr: 0 },
      ],
    });

    assert.equal(summary.rolloverBalanceIdr, 800_000);
    // Total expected expense = 600k + 1.2m + 300k + 400k = 2.500.000
    assert.equal(summary.totalExpectedExpenseIdr, 2_500_000);
    // Total actual expense = 450k (personalShare!) + 1.2m + 350k + 0 = 2.000.000
    assert.equal(summary.totalActualExpenseIdr, 2_000_000);
    assert.equal(summary.totalRemainingExpenseIdr, 500_000);
    assert.equal(summary.status, 'on_track');

    const byBucket = new Map(summary.buckets.map((b) => [b.bucket, b]));
    assert.equal(byBucket.get('income')?.actualIdr, 3_200_000);
    assert.equal(byBucket.get('income')?.status, 'on_track');
    assert.equal(byBucket.get('expense')?.actualIdr, 450_000);
    assert.equal(byBucket.get('expense')?.status, 'on_track');
    assert.equal(byBucket.get('bill')?.status, 'on_track');
    assert.equal(byBucket.get('debt')?.status, 'over_budget');
    assert.equal(byBucket.get('debt')?.remainingIdr, -50_000);
  });

  it('menandai status keseluruhan over_budget jika total realisasi pengeluaran melebihi total target', () => {
    const expectedByCategoryId = new Map<string, number>([['cat-food', 200_000]]);
    const summary = computeFiveBucketSummary({
      month: '2026-12',
      rolloverBalanceIdr: 0,
      categories: SAMPLE_CATEGORIES,
      expectedByCategoryId,
      transactionsInMonth: [
        { type: 'expense', categoryId: 'cat-food', totalAmountIdr: 150_000, personalShareIdr: 150_000 },
        // Pengeluaran tanpa kategori masuk bucket expense
        { type: 'expense', categoryId: null, totalAmountIdr: 100_000, personalShareIdr: 100_000 },
      ],
    });

    assert.equal(summary.totalExpectedExpenseIdr, 200_000);
    assert.equal(summary.totalActualExpenseIdr, 250_000);
    assert.equal(summary.totalRemainingExpenseIdr, -50_000);
    assert.equal(summary.status, 'over_budget');
  });

  it('menghitung personalBurdenLimitIdr dan personalBurdenActualIdr hanya dari expense + bill + debt (mengecualikan savings & income)', () => {
    const expectedByCategoryId = new Map<string, number>([
      ['cat-income', 5_000_000],
      ['cat-food', 600_000],
      ['cat-rent', 1_200_000],
      ['cat-debt', 300_000],
      ['cat-save', 900_000],
    ]);

    const summary = computeFiveBucketSummary({
      month: '2026-12',
      rolloverBalanceIdr: 0,
      categories: SAMPLE_CATEGORIES,
      expectedByCategoryId,
      transactionsInMonth: [
        { type: 'income', categoryId: 'cat-income', totalAmountIdr: 5_000_000, personalShareIdr: 0 },
        { type: 'expense', categoryId: 'cat-food', totalAmountIdr: 400_000, personalShareIdr: 400_000 },
        { type: 'group_split', categoryId: 'cat-rent', totalAmountIdr: 1_500_000, personalShareIdr: 500_000 },
        { type: 'expense', categoryId: 'cat-debt', totalAmountIdr: 250_000, personalShareIdr: 250_000 },
        // Tabungan tidak boleh dihitung ke personalBurdenActualIdr
        { type: 'expense', categoryId: 'cat-save', totalAmountIdr: 700_000, personalShareIdr: 700_000 },
        // Pengeluaran tanpa kategori masuk ke bucket expense -> ikut dihitung
        { type: 'expense', categoryId: null, totalAmountIdr: 50_000, personalShareIdr: 50_000 },
        { type: 'transfer', categoryId: null, totalAmountIdr: 300_000, personalShareIdr: 0 },
      ],
    });

    // Total seluruh pos keluar (termasuk savings)
    assert.equal(summary.totalExpectedExpenseIdr, 3_000_000);
    assert.equal(summary.totalActualExpenseIdr, 1_900_000);

    // Batas & Beban Pribadi hanya expense (600k) + bill (1.2m) + debt (300k) = 2.100.000
    assert.equal(summary.personalBurdenLimitIdr, 2_100_000);
    // Realisasi Beban Pribadi: 400k + 500k (personalShare) + 250k + 50k (uncategorized) = 1.200.000
    assert.equal(summary.personalBurdenActualIdr, 1_200_000);
  });

  it('mengembalikan personalBurdenLimitIdr === 0 jika belum ada target kategori yang diatur', () => {
    const summary = computeFiveBucketSummary({
      month: '2026-12',
      rolloverBalanceIdr: 0,
      categories: SAMPLE_CATEGORIES,
      expectedByCategoryId: new Map<string, number>(),
      transactionsInMonth: [
        { type: 'expense', categoryId: 'cat-food', totalAmountIdr: 75_000, personalShareIdr: 75_000 },
        { type: 'expense', categoryId: 'cat-save', totalAmountIdr: 200_000, personalShareIdr: 200_000 },
      ],
    });

    assert.equal(summary.personalBurdenLimitIdr, 0);
    assert.equal(summary.personalBurdenActualIdr, 75_000);
  });
});

describe('computeMonthlyAnalytics', () => {
  it('mengurutkan kategori pengeluaran terbesar berbasis personalShareIdr dan basis points integer', () => {
    const analytics = computeMonthlyAnalytics({
      month: '2026-12',
      categories: SAMPLE_CATEGORIES,
      transactionsInMonth: [
        { type: 'expense', categoryId: 'cat-rent', totalAmountIdr: 1_500_000, personalShareIdr: 1_500_000 },
        { type: 'group_split', categoryId: 'cat-food', totalAmountIdr: 900_000, personalShareIdr: 300_000 },
        { type: 'expense', categoryId: 'cat-food', totalAmountIdr: 200_000, personalShareIdr: 200_000 },
      ],
    });

    assert.equal(analytics.totalSpendingIdr, 2_000_000);
    assert.equal(analytics.categories.length, 2);
    assert.equal(analytics.categories[0]?.categoryName, 'Sewa & Utilitas Kos');
    assert.equal(analytics.categories[0]?.totalIdr, 1_500_000);
    assert.equal(analytics.categories[0]?.percentageBps, 7_500); // 75.00%
    assert.equal(analytics.categories[1]?.categoryName, 'Makan & Minum');
    assert.equal(analytics.categories[1]?.totalIdr, 500_000);
    assert.equal(analytics.categories[1]?.percentageBps, 2_500); // 25.00%
  });
});

describe('Recurring Bills & Double-Pay Protection', () => {
  it('menghitung status paid, unpaid, dan overdue dengan aman pada akhir bulan (tanggal 31 di Feb)', () => {
    assert.equal(
      computeBillMonthStatus({
        dueDay: 31,
        monthKey: '2026-02',
        hasPayment: false,
        todayWib: { monthKey: '2026-02', day: 28 },
      }),
      'unpaid'
    );
    assert.equal(
      computeBillMonthStatus({
        dueDay: 10,
        monthKey: '2026-12',
        hasPayment: false,
        todayWib: { monthKey: '2026-12', day: 11 },
      }),
      'overdue'
    );
    assert.equal(
      computeBillMonthStatus({
        dueDay: 10,
        monthKey: '2026-12',
        hasPayment: true,
        todayWib: { monthKey: '2026-12', day: 15 },
      }),
      'paid'
    );
  });

  it('menolak pembayaran ganda pada month_key yang sama dengan 409 BillAlreadyPaid', () => {
    assert.doesNotThrow(() => assertBillPayableForMonth(false));
    assert.throws(
      () => assertBillPayableForMonth(true),
      (err: unknown) => {
        assert(err instanceof AppError);
        assert.equal(err.statusCode, 409);
        assert.equal(err.code, 'BillAlreadyPaid');
        return true;
      }
    );
  });
});
