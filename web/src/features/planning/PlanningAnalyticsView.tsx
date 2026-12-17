import { useState } from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import { formatPeriodMonthLabel } from '../../lib/format';
import { useFinanceStore } from '../../stores/financeStore';
import { BillsPanel } from '../bills/BillsPanel';
import { GoalsPanel } from '../goals/GoalsPanel';
import { BudgetAnalyticsPanel } from './BudgetAnalyticsPanel';

export type PlanningSubTab = 'budgets' | 'bills' | 'goals';

interface PlanningAnalyticsViewProps {
  initialSubTab?: PlanningSubTab;
  onBack: () => void;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

function getDefaultMonthKey(): string {
  const now = new Date();
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
}

function shiftMonthKey(monthKey: string, delta: number): string {
  const match = /^(\d{4})-(\d{2})$/.exec(monthKey);
  if (!match) return getDefaultMonthKey();
  const year = Number(match[1]);
  const monthIdx = Number(match[2]) - 1 + delta;
  const target = new Date(year, monthIdx, 1);
  return `${target.getFullYear()}-${String(target.getMonth() + 1).padStart(2, '0')}`;
}

export function PlanningAnalyticsView({
  initialSubTab = 'budgets',
  onBack,
  onShowFeedback,
}: PlanningAnalyticsViewProps) {
  const { summary } = useFinanceStore();

  const [subTab, setSubTab] = useState<PlanningSubTab>(initialSubTab);
  const [selectedMonth, setSelectedMonth] = useState<string>(
    () => summary?.periodMonth ?? getDefaultMonthKey()
  );

  return (
    <section aria-label="Perencanaan dan Analitik" className="space-y-4">
      {/* Header + Back */}
      <div className="flex items-center justify-between gap-2.5">
        <div className="flex min-w-0 items-center gap-2.5">
          <button
            type="button"
            onClick={onBack}
            aria-label="Kembali ke Beranda"
            className="kf-card flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <ChevronLeft className="h-5 w-5" aria-hidden="true" />
          </button>
          <div className="min-w-0">
            <h1 className="truncate text-[20px] font-bold text-[var(--kf-text-primary)]">
              Perencanaan
            </h1>
            <p className="text-[12px] text-[var(--kf-text-secondary)]">
              Anggaran, tagihan rutin, dan target tabungan
            </p>
          </div>
        </div>

        {/* Period Switcher */}
        <div className="kf-card flex shrink-0 items-center gap-1 rounded-full px-1.5 py-1">
          <button
            type="button"
            aria-label="Periode sebelumnya"
            onClick={() => setSelectedMonth((prev) => shiftMonthKey(prev, -1))}
            className="flex h-8 w-8 items-center justify-center rounded-full text-[var(--kf-text-primary)] hover:bg-[var(--kf-bg-inset)]"
          >
            <ChevronLeft className="h-4 w-4" aria-hidden="true" />
          </button>
          <span className="kf-tabular min-w-[68px] text-center text-[12.5px] font-semibold text-[var(--kf-text-primary)]">
            {formatPeriodMonthLabel(selectedMonth)}
          </span>
          <button
            type="button"
            aria-label="Periode berikutnya"
            onClick={() => setSelectedMonth((prev) => shiftMonthKey(prev, 1))}
            className="flex h-8 w-8 items-center justify-center rounded-full text-[var(--kf-text-primary)] hover:bg-[var(--kf-bg-inset)]"
          >
            <ChevronRight className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>
      </div>

      {/* 3 Sub-Tab Pill Switcher */}
      <div
        role="tablist"
        aria-label="Pilih modul perencanaan"
        className="grid grid-cols-3 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
      >
        {(
          [
            { id: 'budgets', label: 'Anggaran' },
            { id: 'bills', label: 'Tagihan' },
            { id: 'goals', label: 'Target' },
          ] as Array<{ id: PlanningSubTab; label: string }>
        ).map((tab) => {
          const active = subTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => setSubTab(tab.id)}
              className={`h-10 rounded-full text-[13.5px] transition-all ${
                active
                  ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
                  : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
              }`}
            >
              {tab.label}
            </button>
          );
        })}
      </div>

      {subTab === 'budgets' && (
        <BudgetAnalyticsPanel month={selectedMonth} onShowFeedback={onShowFeedback} />
      )}
      {subTab === 'bills' && (
        <BillsPanel month={selectedMonth} onShowFeedback={onShowFeedback} />
      )}
      {subTab === 'goals' && (
        <GoalsPanel month={selectedMonth} onShowFeedback={onShowFeedback} />
      )}
    </section>
  );
}
