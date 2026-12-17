import { useEffect, useState, type FormEvent } from 'react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { resolveCategoryIcon } from '../../lib/categories';
import {
  formatPeriodMonthLabel,
  formatRupiah,
  formatThousandsInput,
  parseRupiahInput,
} from '../../lib/format';
import type {
  BudgetsSummaryResponse,
  CategoryBucket,
  CategoryBudgetItem,
} from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';

interface BudgetSetupSheetProps {
  open: boolean;
  month: string;
  categories: CategoryBudgetItem[];
  onClose: () => void;
  onSaved: (updated: BudgetsSummaryResponse) => void;
}

const BUCKET_ORDER: CategoryBucket[] = ['expense', 'bill', 'debt', 'savings', 'income'];

const BUCKET_TITLES: Record<CategoryBucket, string> = {
  expense: 'Kebutuhan (Expense)',
  bill: 'Tagihan (Bill)',
  debt: 'Cicilan & Utang (Debt)',
  savings: 'Tabungan (Saving)',
  income: 'Target Pemasukan',
};

export function BudgetSetupSheet({
  open,
  month,
  categories,
  onClose,
  onSaved,
}: BudgetSetupSheetProps) {
  const { refreshAll } = useFinanceStore();
  const [inputs, setInputs] = useState<Record<string, string>>({});
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    const next: Record<string, string> = {};
    for (const cat of categories) {
      next[cat.categoryId] =
        cat.expectedIdr > 0 ? formatThousandsInput(String(cat.expectedIdr)) : '';
    }
    setInputs(next);
  }, [open, categories]);

  const personalBurdenDraftIdr = categories
    .filter((c) => c.bucket === 'expense' || c.bucket === 'bill' || c.bucket === 'debt')
    .reduce((sum, c) => sum + parseRupiahInput(inputs[c.categoryId] ?? ''), 0);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (categories.length === 0) {
      setErrorMessage('Belum ada kategori anggaran tersedia.');
      return;
    }

    setIsSubmitting(true);
    try {
      const items = categories.map((cat) => ({
        categoryId: cat.categoryId,
        expectedAmountIdr: parseRupiahInput(inputs[cat.categoryId] ?? ''),
      }));
      const updated = await kosFlowApi.updateBudgets(month, items);
      await refreshAll({ silent: true });
      onClose();
      onSaved(updated);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan target anggaran.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Atur Anggaran Periode"
      subtitle={`Periode ${formatPeriodMonthLabel(month)}. Batas pengeluaran bulanan menjumlahkan Kebutuhan + Tagihan + Cicilan.`}
      footer={
        <div className="space-y-2.5">
          <div className="flex items-center justify-between text-[13px] font-semibold">
            <span className="text-[var(--kf-text-secondary)]">Total Batas Beban Bulanan</span>
            <span className="kf-tabular text-[var(--kf-text-primary)]">
              {formatRupiah(personalBurdenDraftIdr)}
            </span>
          </div>
          <button
            type="submit"
            form="budget-setup-form"
            disabled={isSubmitting || categories.length === 0}
            className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
          >
            {isSubmitting ? 'Menyimpan...' : 'Simpan Target Anggaran'}
          </button>
        </div>
      }
    >
      <form id="budget-setup-form" onSubmit={handleSubmit} className="space-y-5" noValidate>
        {BUCKET_ORDER.map((bucket) => {
          const bucketCats = categories.filter((c) => c.bucket === bucket);
          if (bucketCats.length === 0) return null;

          return (
            <div key={bucket} className="space-y-2.5">
              <h3 className="text-[13px] font-semibold text-[var(--kf-text-secondary)]">
                {BUCKET_TITLES[bucket]}
              </h3>
              <div className="space-y-2">
                {bucketCats.map((cat) => {
                  const Icon = resolveCategoryIcon(cat.icon);
                  const inputId = `budget-cat-${cat.categoryId}`;
                  return (
                    <div
                      key={cat.categoryId}
                      className="kf-card flex items-center justify-between gap-3 rounded-2xl px-3.5 py-2.5"
                    >
                      <label
                        htmlFor={inputId}
                        className="flex min-w-0 flex-1 items-center gap-2.5 text-[14px] font-semibold text-[var(--kf-text-primary)]"
                      >
                        <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]">
                          <Icon className="h-4 w-4" aria-hidden="true" />
                        </span>
                        <span className="truncate">{cat.categoryName}</span>
                      </label>

                      <div className="flex h-10 w-[144px] shrink-0 items-center gap-1 rounded-xl border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-2.5 focus-within:border-[#0A84FF]">
                        <span className="text-[12px] font-semibold text-[var(--kf-text-secondary)]">
                          Rp
                        </span>
                        <input
                          id={inputId}
                          type="text"
                          inputMode="numeric"
                          value={inputs[cat.categoryId] ?? ''}
                          onChange={(e) =>
                            setInputs((prev) => ({
                              ...prev,
                              [cat.categoryId]: formatThousandsInput(e.target.value),
                            }))
                          }
                          placeholder="0"
                          className="kf-tabular w-full bg-transparent text-right text-[16px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
                        />
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          );
        })}

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
