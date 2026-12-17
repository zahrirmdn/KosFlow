import { useCallback, useEffect, useState } from 'react';
import { SlidersHorizontal } from 'lucide-react';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { StripedProgressBar } from '../../components/ui/StripedProgressBar';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { resolveCategoryIcon } from '../../lib/categories';
import { formatRupiah } from '../../lib/format';
import type {
  BudgetsSummaryResponse,
  CategoryBucket,
  MonthlyAnalyticsResponse,
} from '../../lib/types';
import { useThemeStore } from '../../stores/themeStore';
import { BudgetSetupSheet } from './BudgetSetupSheet';

interface BudgetAnalyticsPanelProps {
  month: string;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

const BUCKET_META: Record<CategoryBucket, { label: string; hint: string }> = {
  expense: { label: 'Kebutuhan (Expense)', hint: 'Makan, transportasi, kebutuhan harian' },
  bill: { label: 'Tagihan (Bill)', hint: 'Sewa kos, listrik, air, internet' },
  debt: { label: 'Cicilan & Utang (Debt)', hint: 'Cicilan rutin dan kewajiban bulanan' },
  savings: { label: 'Tabungan (Saving)', hint: 'Dana darurat dan alokasi target' },
  income: { label: 'Pemasukan (Income)', hint: 'Gaji, uang saku, dan pemasukan lain' },
};

const DISPLAY_BUCKETS: CategoryBucket[] = ['expense', 'bill', 'debt', 'savings', 'income'];

export function BudgetAnalyticsPanel({ month, onShowFeedback }: BudgetAnalyticsPanelProps) {
  const { isBalanceHidden } = useThemeStore();

  const [budgets, setBudgets] = useState<BudgetsSummaryResponse | null>(null);
  const [analytics, setAnalytics] = useState<MonthlyAnalyticsResponse | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [setupOpen, setSetupOpen] = useState(false);

  const loadData = useCallback(async () => {
    setIsLoading(true);
    setErrorMessage(null);
    try {
      const [b, a] = await Promise.all([
        kosFlowApi.getBudgets(month),
        kosFlowApi.getMonthlyAnalytics(month),
      ]);
      setBudgets(b);
      setAnalytics(a);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memuat ringkasan anggaran.'
      );
    } finally {
      setIsLoading(false);
    }
  }, [month]);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  if (isLoading && !budgets) {
    return (
      <div className="space-y-4">
        <SkeletonCard height={180} label="Memuat ringkasan anggaran bulanan" />
        <SkeletonCard height={180} label="Memuat ringkasan 5 bucket" />
      </div>
    );
  }

  const limitIdr = budgets?.personalBurdenLimitIdr ?? 0;
  const actualIdr = budgets?.personalBurdenActualIdr ?? 0;
  const remainingIdr = limitIdr - actualIdr;
  const rolloverIdr = budgets?.rolloverBalanceIdr ?? 0;
  const progress = limitIdr > 0 ? actualIdr / limitIdr : 0;
  const isOver = limitIdr > 0 && actualIdr > limitIdr;

  return (
    <div className="space-y-4">
      {errorMessage && <ErrorBanner message={errorMessage} onRetry={() => void loadData()} />}

      {/* Kartu Batas Pengeluaran Bulanan (REQ-BDG-03: expense + bill + debt) */}
      <div className="kf-card space-y-4 rounded-[26px] p-5">
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-[13px] font-medium text-[var(--kf-text-secondary)]">
              Batas Pengeluaran Bulanan
            </p>
            <h2 className="kf-tabular mt-1 text-[28px] font-bold leading-tight text-[var(--kf-text-primary)]">
              {formatRupiah(limitIdr, { hidden: isBalanceHidden })}
            </h2>
            <p className="mt-1 text-[12px] text-[var(--kf-text-secondary)]">
              Pos Kebutuhan + Tagihan + Cicilan (di luar Tabungan)
            </p>
          </div>

          <span
            className={`shrink-0 rounded-full px-3 py-1 text-[11.5px] font-semibold ${
              limitIdr === 0
                ? 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]'
                : isOver
                  ? 'bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]'
                  : 'bg-[#0A84FF]/12 text-[var(--kf-accent-text)]'
            }`}
          >
            {limitIdr === 0 ? 'Belum Diatur' : isOver ? 'Melebihi Batas' : 'Sesuai Rencana'}
          </span>
        </div>

        <StripedProgressBar progress={progress} label="Progres batas pengeluaran bulanan" />

        <div className="grid grid-cols-3 gap-2">
          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11px] font-medium text-[var(--kf-text-secondary)]">Terpakai</p>
            <p className="kf-tabular mt-1 truncate text-[13.5px] font-bold text-[var(--kf-text-primary)]">
              {formatRupiah(actualIdr, { hidden: isBalanceHidden })}
            </p>
          </div>

          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11px] font-medium text-[var(--kf-text-secondary)]">Sisa</p>
            <p
              className={`kf-tabular mt-1 truncate text-[13.5px] font-bold ${
                remainingIdr < 0
                  ? 'text-[var(--kf-danger-text)]'
                  : 'text-[var(--kf-success-text)]'
              }`}
            >
              {formatRupiah(remainingIdr, { hidden: isBalanceHidden })}
            </p>
          </div>

          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11px] font-medium text-[var(--kf-text-secondary)]">
              Rollover Awal
            </p>
            <p className="kf-tabular mt-1 truncate text-[13.5px] font-bold text-[var(--kf-text-primary)]">
              {formatRupiah(rolloverIdr, { hidden: isBalanceHidden })}
            </p>
          </div>
        </div>

        <button
          type="button"
          onClick={() => setSetupOpen(true)}
          className="flex h-[46px] w-full items-center justify-center gap-2 rounded-2xl bg-[#006BE6] text-[14px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-[0.98]"
        >
          <SlidersHorizontal className="h-4 w-4" aria-hidden="true" />
          <span>Atur Anggaran</span>
        </button>
      </div>

      {/* Ringkasan 5 Bucket Alokasi */}
      <div className="kf-card space-y-3.5 rounded-[24px] p-4">
        <h3 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
          Ringkasan 5 Bucket Alokasi
        </h3>

        <div className="space-y-3">
          {DISPLAY_BUCKETS.map((bucketKey) => {
            const item = budgets?.buckets.find((b) => b.bucket === bucketKey);
            const expected = item?.expectedIdr ?? 0;
            const actual = item?.actualIdr ?? 0;
            const ratio = expected > 0 ? Math.min(1, actual / expected) : actual > 0 ? 1 : 0;
            const over = bucketKey !== 'income' && expected > 0 && actual > expected;
            const meta = BUCKET_META[bucketKey];

            return (
              <div key={bucketKey} className="kf-inset space-y-2 rounded-2xl p-3.5">
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <p className="text-[13.5px] font-semibold text-[var(--kf-text-primary)]">
                      {meta.label}
                    </p>
                    <p className="text-[11.5px] text-[var(--kf-text-secondary)]">{meta.hint}</p>
                  </div>
                  <span className="kf-tabular shrink-0 text-right text-[12.5px] font-semibold text-[var(--kf-text-primary)]">
                    {formatRupiah(actual, { hidden: isBalanceHidden })}
                    {expected > 0 && (
                      <span className="font-normal text-[var(--kf-text-secondary)]">
                        {' '}
                        / {formatRupiah(expected, { hidden: isBalanceHidden })}
                      </span>
                    )}
                  </span>
                </div>

                <div className="h-2 w-full overflow-hidden rounded-full bg-[var(--kf-bg-card)]">
                  <div
                    className={`h-full rounded-full transition-[width] duration-300 ${
                      over
                        ? 'bg-[#EF4444]'
                        : bucketKey === 'savings' || bucketKey === 'income'
                          ? 'bg-[#10B981]'
                          : 'bg-[#0A84FF]'
                    }`}
                    style={{ width: `${Math.round(ratio * 100)}%` }}
                  />
                </div>
              </div>
            );
          })}
        </div>
      </div>

      {/* Analitik Top Spending Categories */}
      <div className="kf-card space-y-3.5 rounded-[24px] p-4">
        <div className="flex items-center justify-between gap-2">
          <h3 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
            Pengeluaran Terbesar
          </h3>
          <span className="kf-tabular text-[12.5px] font-semibold text-[var(--kf-text-secondary)]">
            {formatRupiah(analytics?.totalSpendingIdr ?? 0, { hidden: isBalanceHidden })}
          </span>
        </div>

        {!analytics || analytics.categories.length === 0 ? (
          <EmptyStateCard
            icon={SlidersHorizontal}
            title="Belum ada pengeluaran"
            message="Pengeluaran pribadi dan porsi patungan Anda pada periode ini akan muncul di sini."
          />
        ) : (
          <div className="space-y-3">
            {analytics.categories.map((cat, idx) => {
              const Icon = resolveCategoryIcon(cat.icon, 'expense');
              const percentNum = cat.percentageBps / 100;
              const percentLabel = `${percentNum.toFixed(1).replace('.', ',')}%`;
              const barColorClass =
                idx === 0
                  ? 'bg-[#0A84FF]'
                  : idx === 1
                    ? 'bg-[#52525B] dark:bg-[#A1A1AA]'
                    : 'bg-[#A1A1AA] dark:bg-[#6E6E73]';

              return (
                <div key={`${cat.categoryId ?? 'none'}-${idx}`} className="space-y-1.5">
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex min-w-0 items-center gap-2">
                      <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-full bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]">
                        <Icon className="h-3.5 w-3.5" aria-hidden="true" />
                      </span>
                      <span className="truncate text-[13.5px] font-semibold text-[var(--kf-text-primary)]">
                        {cat.categoryName}
                      </span>
                      <span className="kf-tabular shrink-0 text-[12px] font-medium text-[var(--kf-text-secondary)]">
                        {percentLabel}
                      </span>
                    </div>

                    <span className="kf-tabular shrink-0 text-[13.5px] font-bold text-[var(--kf-text-primary)]">
                      {formatRupiah(cat.totalIdr, { hidden: isBalanceHidden })}
                    </span>
                  </div>

                  <div className="h-2 w-full overflow-hidden rounded-full bg-[var(--kf-bg-inset)]">
                    <div
                      className={`h-full rounded-full transition-[width] duration-300 ${barColorClass}`}
                      style={{ width: `${Math.max(4, Math.min(100, percentNum))}%` }}
                    />
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      <BudgetSetupSheet
        open={setupOpen}
        month={month}
        categories={budgets?.categories ?? []}
        onClose={() => setSetupOpen(false)}
        onSaved={(updated) => {
          setBudgets(updated);
          onShowFeedback(
            'success',
            'Anggaran Disimpan',
            'Target anggaran bulanan Anda berhasil diperbarui.'
          );
        }}
      />
    </div>
  );
}
