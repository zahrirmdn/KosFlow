import { useMemo, useState } from 'react';
import {
  ArrowDownLeft,
  ArrowLeftRight,
  ArrowUpRight,
  CalendarClock,
  ChevronRight,
  PieChart,
  Receipt,
  ScanLine,
  Target,
} from 'lucide-react';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { StripedProgressBar } from '../../components/ui/StripedProgressBar';
import { formatPeriodMonthLabel, formatRupiah } from '../../lib/format';
import type { TransactionDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import type { PlanningSubTab } from '../planning/PlanningAnalyticsView';
import { TransactionListSection } from '../transactions/TransactionListSection';

type HistoryFilter = 'all' | 'expense' | 'income' | 'transfer';

interface HomeTabProps {
  onOpenNewTransaction: (initialType: 'expense' | 'income' | 'transfer') => void;
  onOpenScan: () => void;
  onSelectTransaction: (tx: TransactionDTO) => void;
  onOpenPlanning: (subTab: PlanningSubTab) => void;
}

const FILTER_OPTIONS: Array<{ id: HistoryFilter; label: string }> = [
  { id: 'all', label: 'Semua' },
  { id: 'expense', label: 'Pengeluaran' },
  { id: 'income', label: 'Pemasukan' },
  { id: 'transfer', label: 'Transfer' },
];

export function HomeTab({
  onOpenNewTransaction,
  onOpenScan,
  onSelectTransaction,
  onOpenPlanning,
}: HomeTabProps) {
  const {
    summary,
    wallets,
    transactions,
    bills,
    goalsData,
    walletById,
    categoryById,
    isLoading,
    errorMessage,
    refreshAll,
  } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [filter, setFilter] = useState<HistoryFilter>('all');

  const activeTotalBalanceIdr = useMemo(() => {
    if (summary) return summary.totalWalletBalanceIdr;
    return wallets.reduce((acc, w) => acc + w.balanceIdr, 0);
  }, [summary, wallets]);

  const monthlyIncomeIdr = summary?.monthlyIncomeIdr ?? 0;
  const monthlyExpenseIdr = summary?.monthlyExpenseIdr ?? 0;
  const receivableIdr = summary?.totalReceivableIdr ?? 0;
  const payableIdr = summary?.totalPayableIdr ?? 0;
  const netGroupPositionIdr = receivableIdr - payableIdr;

  const budgetLimitIdr = summary?.monthlyBudgetLimitIdr ?? 0;
  const budgetActualIdr = summary?.monthlyPersonalBurdenActualIdr ?? monthlyExpenseIdr;
  const budgetProgress = budgetLimitIdr > 0 ? budgetActualIdr / budgetLimitIdr : 0;
  const budgetRemainingIdr = budgetLimitIdr - budgetActualIdr;
  const budgetUsagePercent = budgetLimitIdr > 0 ? Math.round(budgetProgress * 100) : 0;
  const unpaidBillsCount = useMemo(
    () => bills.filter((bill) => bill.monthStatus !== 'paid').length,
    [bills]
  );
  const activeGoalsCount = goalsData?.summary.activeGoalsCount ?? 0;

  const filteredTransactions = useMemo(() => {
    if (filter === 'all') return transactions;
    if (filter === 'expense') {
      return transactions.filter((tx) => tx.type === 'expense' || tx.type === 'group_split');
    }
    return transactions.filter((tx) => tx.type === filter);
  }, [transactions, filter]);

  if (isLoading) {
    return (
      <section aria-label="Ringkasan Beranda" className="space-y-4">
        <SkeletonCard height={190} label="Memuat ringkasan saldo" />
        <SkeletonCard height={86} label="Memuat aksi cepat" />
        <SkeletonCard height={160} label="Memuat riwayat transaksi" />
      </section>
    );
  }

  return (
    <section aria-label="Ringkasan Beranda" className="space-y-5">
      {errorMessage && (
        <ErrorBanner message={errorMessage} onRetry={() => void refreshAll()} />
      )}

      {/* Hero Ringkasan Saldo */}
      <div className="kf-card rounded-[26px] p-5">
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <p className="text-[13px] font-medium text-[var(--kf-text-secondary)]">
              Total Saldo Bersih
            </p>
            <h1 className="kf-tabular mt-1 truncate text-[32px] font-bold leading-tight tracking-[-0.02em] text-[var(--kf-text-primary)]">
              {formatRupiah(activeTotalBalanceIdr, { hidden: isBalanceHidden })}
            </h1>
          </div>

          {summary?.periodMonth && (
            <span className="shrink-0 rounded-full bg-[var(--kf-bg-inset)] px-3 py-1 text-[11.5px] font-semibold text-[var(--kf-text-secondary)]">
              {formatPeriodMonthLabel(summary.periodMonth)}
            </span>
          )}
        </div>

        <div className="mt-4 grid grid-cols-3 gap-2.5">
          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">Pemasukan</p>
            <p className="kf-tabular mt-1 truncate text-[14.5px] font-bold text-[var(--kf-success-text)]">
              {formatRupiah(monthlyIncomeIdr, { hidden: isBalanceHidden })}
            </p>
          </div>

          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">Pengeluaran</p>
            <p className="kf-tabular mt-1 truncate text-[14.5px] font-bold text-[var(--kf-text-primary)]">
              {formatRupiah(monthlyExpenseIdr, { hidden: isBalanceHidden })}
            </p>
          </div>

          <div className="kf-inset rounded-2xl p-3">
            <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">Posisi Kos</p>
            <p
              className={`kf-tabular mt-1 truncate text-[14.5px] font-bold ${
                netGroupPositionIdr > 0
                  ? 'text-[var(--kf-success-text)]'
                  : netGroupPositionIdr < 0
                    ? 'text-[var(--kf-danger-text)]'
                    : 'text-[var(--kf-text-primary)]'
              }`}
            >
              {isBalanceHidden
                ? 'Rp ••••••'
                : netGroupPositionIdr > 0
                  ? `+${formatRupiah(netGroupPositionIdr)}`
                  : formatRupiah(netGroupPositionIdr)}
            </p>
          </div>
        </div>
      </div>

      {/* Baris Aksi Cepat (4 tombol) */}
      <div className="grid grid-cols-4 gap-2.5" role="group" aria-label="Aksi cepat transaksi">
        <button
          type="button"
          onClick={() => onOpenNewTransaction('expense')}
          className="kf-card flex min-h-[72px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-1.5 py-2.5 transition-transform active:scale-95"
        >
          <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]">
            <ArrowUpRight className="h-[17px] w-[17px]" strokeWidth={2.2} aria-hidden="true" />
          </span>
          <span className="text-[11.5px] font-semibold text-[var(--kf-text-primary)]">
            Pengeluaran
          </span>
        </button>

        <button
          type="button"
          onClick={() => onOpenNewTransaction('income')}
          className="kf-card flex min-h-[72px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-1.5 py-2.5 transition-transform active:scale-95"
        >
          <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#10B981]/14 text-[var(--kf-success-text)]">
            <ArrowDownLeft className="h-[17px] w-[17px]" strokeWidth={2.2} aria-hidden="true" />
          </span>
          <span className="text-[11.5px] font-semibold text-[var(--kf-text-primary)]">
            Pemasukan
          </span>
        </button>

        <button
          type="button"
          onClick={() => onOpenNewTransaction('transfer')}
          className="kf-card flex min-h-[72px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-1.5 py-2.5 transition-transform active:scale-95"
        >
          <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#0A84FF]/14 text-[var(--kf-accent-text)]">
            <ArrowLeftRight className="h-[17px] w-[17px]" strokeWidth={2.2} aria-hidden="true" />
          </span>
          <span className="text-[11.5px] font-semibold text-[var(--kf-text-primary)]">
            Transfer
          </span>
        </button>

        <button
          type="button"
          onClick={onOpenScan}
          className="kf-card flex min-h-[72px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-1.5 py-2.5 transition-transform active:scale-95"
        >
          <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#0A84FF] text-white">
            <ScanLine className="h-[17px] w-[17px]" strokeWidth={2.2} aria-hidden="true" />
          </span>
          <span className="text-[11.5px] font-semibold text-[var(--kf-text-primary)]">
            Scan Struk
          </span>
        </button>
      </div>

      {/* Anggaran Periode Ini + Pintasan 1-Tap */}
      <div className="space-y-3">
        <button
          type="button"
          onClick={() => onOpenPlanning('budgets')}
          className="kf-card block w-full rounded-[24px] p-[18px] text-left transition hover:bg-[var(--kf-bg-inset)]/40 active:scale-[0.99]"
        >
          <div className="mb-3 flex items-center justify-between gap-2">
            <div>
              <h2 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
                Anggaran Periode Ini
              </h2>
              <p className="text-[12px] text-[var(--kf-text-secondary)]">
                {budgetLimitIdr > 0
                  ? budgetRemainingIdr >= 0
                    ? `Sisa batas ${formatRupiah(budgetRemainingIdr, { hidden: isBalanceHidden })}`
                    : `Lewat ${formatRupiah(Math.abs(budgetRemainingIdr), { hidden: isBalanceHidden })}`
                  : 'Ketuk untuk atur alokasi 5-bucket'}
              </p>
            </div>
            <div className="flex items-center gap-1.5">
              <span
                className={`kf-tabular text-[12px] font-semibold ${
                  budgetLimitIdr > 0 && budgetActualIdr > budgetLimitIdr
                    ? 'text-[var(--kf-danger-text)]'
                    : 'text-[var(--kf-accent-text)]'
                }`}
              >
                {budgetLimitIdr > 0 ? `${budgetUsagePercent}%` : 'Atur'}
              </span>
              <ChevronRight
                className="h-4 w-4 text-[var(--kf-text-secondary)]"
                aria-hidden="true"
              />
            </div>
          </div>
          <StripedProgressBar
            progress={budgetProgress}
            label="Progres anggaran periode ini"
          />
          <div className="mt-3 flex items-center justify-between gap-2 text-[12px] text-[var(--kf-text-secondary)]">
            <span>Terpakai</span>
            <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
              {budgetLimitIdr > 0
                ? `${formatRupiah(budgetActualIdr, { hidden: isBalanceHidden })} / ${formatRupiah(
                    budgetLimitIdr,
                    { hidden: isBalanceHidden }
                  )}`
                : formatRupiah(budgetActualIdr, { hidden: isBalanceHidden })}
            </span>
          </div>
        </button>

        {/* Pintasan Modul Perencanaan */}
        <div className="grid grid-cols-3 gap-2.5">
          <button
            type="button"
            onClick={() => onOpenPlanning('budgets')}
            className="kf-card flex min-h-[76px] flex-col justify-between rounded-[18px] p-3 text-left transition hover:bg-[var(--kf-bg-inset)]/60 active:scale-[0.98]"
          >
            <div className="flex h-7 w-7 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
              <PieChart className="h-3.5 w-3.5" aria-hidden="true" />
            </div>
            <div className="mt-2">
              <p className="text-[12px] font-semibold leading-tight text-[var(--kf-text-primary)]">
                Anggaran
              </p>
              <p className="kf-tabular mt-0.5 truncate text-[11px] text-[var(--kf-text-secondary)]">
                {budgetLimitIdr > 0 ? `${budgetUsagePercent}% terpakai` : 'Analitik'}
              </p>
            </div>
          </button>

          <button
            type="button"
            onClick={() => onOpenPlanning('bills')}
            className="kf-card flex min-h-[76px] flex-col justify-between rounded-[18px] p-3 text-left transition hover:bg-[var(--kf-bg-inset)]/60 active:scale-[0.98]"
          >
            <div className="flex h-7 w-7 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
              <CalendarClock className="h-3.5 w-3.5" aria-hidden="true" />
            </div>
            <div className="mt-2">
              <p className="text-[12px] font-semibold leading-tight text-[var(--kf-text-primary)]">
                Tagihan
              </p>
              <p className="kf-tabular mt-0.5 truncate text-[11px] text-[var(--kf-text-secondary)]">
                {unpaidBillsCount > 0 ? `${unpaidBillsCount} belum bayar` : 'Semua lunas'}
              </p>
            </div>
          </button>

          <button
            type="button"
            onClick={() => onOpenPlanning('goals')}
            className="kf-card flex min-h-[76px] flex-col justify-between rounded-[18px] p-3 text-left transition hover:bg-[var(--kf-bg-inset)]/60 active:scale-[0.98]"
          >
            <div className="flex h-7 w-7 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
              <Target className="h-3.5 w-3.5" aria-hidden="true" />
            </div>
            <div className="mt-2">
              <p className="text-[12px] font-semibold leading-tight text-[var(--kf-text-primary)]">
                Target
              </p>
              <p className="kf-tabular mt-0.5 truncate text-[11px] text-[var(--kf-text-secondary)]">
                {activeGoalsCount > 0 ? `${activeGoalsCount} aktif` : 'Tabungan'}
              </p>
            </div>
          </button>
        </div>
      </div>

      {/* Riwayat Transaksi Terbaru */}
      <div className="space-y-3">
        <div className="flex items-center justify-between gap-2">
          <h2 className="text-[18px] font-semibold text-[var(--kf-text-primary)]">
            Riwayat Transaksi
          </h2>
          <span className="kf-tabular text-[12px] font-medium text-[var(--kf-text-secondary)]">
            {filteredTransactions.length} catatan
          </span>
        </div>

        <div
          role="tablist"
          aria-label="Filter riwayat transaksi"
          className="flex gap-1.5 overflow-x-auto pb-0.5"
        >
          {FILTER_OPTIONS.map((option) => {
            const active = filter === option.id;
            return (
              <button
                key={option.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => setFilter(option.id)}
                className={`min-h-[38px] shrink-0 rounded-full px-3.5 text-[12.5px] font-semibold transition-colors ${
                  active
                    ? 'bg-[#1C1F26] text-white dark:bg-[#F5F5F7] dark:text-[#111113]'
                    : 'kf-card text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
                }`}
              >
                {option.label}
              </button>
            );
          })}
        </div>

        {filteredTransactions.length === 0 ? (
          <EmptyStateCard
            icon={Receipt}
            title="Belum ada transaksi"
            message={
              filter === 'all'
                ? 'Catat pengeluaran, pemasukan, atau pindai struk pertama kamu.'
                : 'Tidak ada catatan untuk filter yang dipilih.'
            }
            actionLabel={filter === 'all' ? 'Catat Pengeluaran' : 'Tampilkan Semua'}
            onAction={() => {
              if (filter === 'all') {
                onOpenNewTransaction('expense');
              } else {
                setFilter('all');
              }
            }}
          />
        ) : (
          <TransactionListSection
            transactions={filteredTransactions}
            walletById={walletById}
            categoryById={categoryById}
            isBalanceHidden={isBalanceHidden}
            onSelectTransaction={onSelectTransaction}
          />
        )}
      </div>
    </section>
  );
}
