import { useCallback, useEffect, useMemo, useState } from 'react';
import { Award, Plus, Target } from 'lucide-react';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { StripedProgressBar } from '../../components/ui/StripedProgressBar';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatRupiah, formatShortDateId } from '../../lib/format';
import type { FinancialGoalDTO, GoalsListResponse } from '../../lib/types';
import { useThemeStore } from '../../stores/themeStore';
import { GoalDetailSheet } from './GoalDetailSheet';
import { GoalFormSheet } from './GoalFormSheet';

interface GoalsPanelProps {
  month: string;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

type GoalFilter = 'all' | 'active' | 'completed';

export function GoalsPanel({ month, onShowFeedback }: GoalsPanelProps) {
  const { isBalanceHidden } = useThemeStore();

  const [data, setData] = useState<GoalsListResponse | null>(null);
  const [filter, setFilter] = useState<GoalFilter>('all');
  const [isLoading, setIsLoading] = useState(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const [formOpen, setFormOpen] = useState(false);
  const [editingGoal, setEditingGoal] = useState<FinancialGoalDTO | null>(null);
  const [selectedGoal, setSelectedGoal] = useState<FinancialGoalDTO | null>(null);
  const [openDepositDirectly, setOpenDepositDirectly] = useState(false);

  const loadGoals = useCallback(async () => {
    setIsLoading(true);
    setErrorMessage(null);
    try {
      const res = await kosFlowApi.getGoals(month);
      setData(res);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memuat daftar target.'
      );
    } finally {
      setIsLoading(false);
    }
  }, [month]);

  useEffect(() => {
    void loadGoals();
  }, [loadGoals]);

  const goals = data?.goals ?? [];
  const summary = data?.summary;

  const filteredGoals = useMemo(() => {
    if (filter === 'active') return goals.filter((g) => g.status !== 'completed');
    if (filter === 'completed') return goals.filter((g) => g.status === 'completed');
    return goals;
  }, [goals, filter]);

  if (isLoading && !data) {
    return (
      <div className="space-y-4">
        <SkeletonCard height={140} label="Memuat ringkasan tabungan dan target" />
        <SkeletonCard height={160} label="Memuat daftar target" />
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {errorMessage && <ErrorBanner message={errorMessage} onRetry={() => void loadGoals()} />}

      {/* Total Tabungan & Target Summary */}
      <div className="kf-card space-y-3.5 rounded-[26px] p-5">
        <div className="flex items-start justify-between gap-3">
          <div>
            <p className="text-[12.5px] font-medium text-[var(--kf-text-secondary)]">
              Total Tabungan &amp; Target
            </p>
            <p className="kf-tabular mt-1 text-[28px] font-bold leading-tight text-[var(--kf-text-primary)]">
              {formatRupiah(summary?.totalAccumulatedIdr ?? 0, { hidden: isBalanceHidden })}
            </p>
            <p className="mt-1 text-[12px] text-[var(--kf-text-secondary)]">
              {summary?.activeGoalsCount ?? 0} aktif • {summary?.completedGoalsCount ?? 0} tercapai
            </p>
          </div>

          <button
            type="button"
            onClick={() => {
              setEditingGoal(null);
              setFormOpen(true);
            }}
            className="flex min-h-[44px] shrink-0 items-center gap-1.5 rounded-full bg-[#006BE6] px-4 text-[13px] font-semibold text-white shadow-[0_6px_14px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#005EC9] active:scale-95"
          >
            <Plus className="h-4 w-4" strokeWidth={2.4} aria-hidden="true" />
            <span>Target</span>
          </button>
        </div>

        {summary && summary.monthlySavingTargetIdr > 0 && (
          <div className="kf-inset space-y-2 rounded-2xl p-3">
            <div className="flex items-center justify-between text-[12px]">
              <span className="font-medium text-[var(--kf-text-secondary)]">
                Alokasi Tabungan Bulan Ini
              </span>
              <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                {formatRupiah(summary.monthlySavingActualIdr, { hidden: isBalanceHidden })} /{' '}
                {formatRupiah(summary.monthlySavingTargetIdr, { hidden: isBalanceHidden })}
              </span>
            </div>
            <StripedProgressBar
              progress={summary.monthlySavingActualIdr / summary.monthlySavingTargetIdr}
              label="Alokasi tabungan bulan ini"
            />
          </div>
        )}
      </div>

      {/* Filter Chips */}
      <div className="flex gap-1.5" role="tablist" aria-label="Filter target">
        {(
          [
            { id: 'all', label: 'Semua' },
            { id: 'active', label: 'Aktif' },
            { id: 'completed', label: 'Tercapai' },
          ] as Array<{ id: GoalFilter; label: string }>
        ).map((opt) => {
          const active = filter === opt.id;
          return (
            <button
              key={opt.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => setFilter(opt.id)}
              className={`min-h-[38px] rounded-full px-4 text-[12.5px] font-semibold transition-colors ${
                active
                  ? 'bg-[#1C1F26] text-white dark:bg-[#F5F5F7] dark:text-[#111113]'
                  : 'kf-card text-[var(--kf-text-secondary)]'
              }`}
            >
              {opt.label}
            </button>
          );
        })}
      </div>

      {/* Goals List */}
      {filteredGoals.length === 0 ? (
        <EmptyStateCard
          icon={Target}
          title="Belum ada target"
          message="Mulai buat target dana darurat, barang impian, atau pencapaian pribadi Anda."
          actionLabel="Buat Target Pertama"
          onAction={() => {
            setEditingGoal(null);
            setFormOpen(true);
          }}
        />
      ) : (
        <div className="space-y-3">
          {filteredGoals.map((goal) => {
            const percent = Math.round(goal.progressBps / 100);
            return (
              <div key={goal.id} className="kf-card overflow-hidden rounded-[22px]">
                <button
                  type="button"
                  onClick={() => {
                    setOpenDepositDirectly(false);
                    setSelectedGoal(goal);
                  }}
                  className="block w-full space-y-3 p-4 text-left"
                >
                  <div className="flex items-start justify-between gap-2.5">
                    <div className="min-w-0 flex-1">
                      <span className="inline-block rounded-full bg-[var(--kf-bg-inset)] px-2.5 py-0.5 text-[11px] font-semibold text-[var(--kf-text-secondary)]">
                        {goal.areaOfLife}
                      </span>
                      <h3 className="mt-1.5 truncate text-[16px] font-bold text-[var(--kf-text-primary)]">
                        {goal.title}
                      </h3>
                    </div>

                    <span className="kf-tabular shrink-0 rounded-full bg-[#0A84FF]/12 px-2.5 py-1 text-[12px] font-bold text-[var(--kf-accent-text)]">
                      {percent}%
                    </span>
                  </div>

                  <StripedProgressBar progress={goal.progressBps / 10000} label={goal.title} />

                  <div className="flex items-center justify-between gap-2 text-[13px]">
                    <span className="kf-tabular font-bold text-[var(--kf-text-primary)]">
                      {formatRupiah(goal.currentAmountIdr, { hidden: isBalanceHidden })}
                      {goal.targetAmountIdr > 0 && (
                        <span className="font-normal text-[var(--kf-text-secondary)]">
                          {' '}
                          / {formatRupiah(goal.targetAmountIdr, { hidden: isBalanceHidden })}
                        </span>
                      )}
                    </span>

                    {goal.deadlineDate && (
                      <span className="text-[12px] text-[var(--kf-text-secondary)]">
                        {formatShortDateId(goal.deadlineDate)}
                      </span>
                    )}
                  </div>

                  {goal.reward && (
                    <p className="flex items-center gap-1.5 text-[12px] font-medium text-[var(--kf-text-secondary)]">
                      <Award className="h-3.5 w-3.5 text-[var(--kf-accent-text)]" aria-hidden="true" />
                      <span className="truncate">{goal.reward}</span>
                    </p>
                  )}
                </button>

                <div className="flex items-center justify-between gap-2 border-t border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-4 py-2.5">
                  <span className="text-[12px] text-[var(--kf-text-secondary)]">
                    {goal.steps.length > 0
                      ? `${goal.steps.filter((s) => s.isCompleted).length}/${goal.steps.length} langkah selesai`
                      : 'Ketuk kartu untuk checklist'}
                  </span>
                  <button
                    type="button"
                    onClick={() => {
                      setOpenDepositDirectly(true);
                      setSelectedGoal(goal);
                    }}
                    className="min-h-[36px] rounded-xl bg-[#006BE6] px-3 text-[12px] font-semibold text-white hover:bg-[#005EC9]"
                  >
                    Setor Dana
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      <GoalFormSheet
        open={formOpen}
        editingGoal={editingGoal}
        onClose={() => {
          setFormOpen(false);
          setEditingGoal(null);
        }}
        onSaved={(title, message) => {
          void loadGoals();
          onShowFeedback('success', title, message);
        }}
        onDeleted={(title, message) => {
          setSelectedGoal(null);
          void loadGoals();
          onShowFeedback('success', title, message);
        }}
      />

      <GoalDetailSheet
        open={Boolean(selectedGoal)}
        goal={
          selectedGoal
            ? goals.find((g) => g.id === selectedGoal.id) ?? selectedGoal
            : null
        }
        initialOpenDeposit={openDepositDirectly}
        onClose={() => {
          setSelectedGoal(null);
          setOpenDepositDirectly(false);
        }}
        onEditGoal={(goal) => {
          setEditingGoal(goal);
          setFormOpen(true);
        }}
        onGoalUpdated={(updated) => {
          setData((prev) =>
            prev
              ? {
                  ...prev,
                  goals: prev.goals.map((g) => (g.id === updated.id ? updated : g)),
                }
              : prev
          );
          setSelectedGoal(updated);
        }}
        onContributed={(title, message) => {
          void loadGoals();
          onShowFeedback('success', title, message);
        }}
      />
    </div>
  );
}
