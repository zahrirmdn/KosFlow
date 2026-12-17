import { useEffect, useId, useState, type FormEvent } from 'react';
import { Award, Check, Pencil, Plus, Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { StripedProgressBar } from '../../components/ui/StripedProgressBar';
import { ApiClientError, createIdempotencyKey, kosFlowApi } from '../../lib/api';
import {
  formatRupiah,
  formatShortDateId,
  formatThousandsInput,
  parseRupiahInput,
} from '../../lib/format';
import { resolveWalletInstitution } from '../../lib/institutions';
import type { FinancialGoalDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

interface GoalDetailSheetProps {
  open: boolean;
  goal: FinancialGoalDTO | null;
  initialOpenDeposit?: boolean;
  onClose: () => void;
  onEditGoal: (goal: FinancialGoalDTO) => void;
  onGoalUpdated: (updated: FinancialGoalDTO) => void;
  onContributed: (title: string, message: string, updatedGoal: FinancialGoalDTO) => void;
}

export function GoalDetailSheet({
  open,
  goal,
  initialOpenDeposit = false,
  onClose,
  onEditGoal,
  onGoalUpdated,
  onContributed,
}: GoalDetailSheetProps) {
  const { wallets, refreshAll } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [depositOpen, setDepositOpen] = useState(false);
  const [depositAmountInput, setDepositAmountInput] = useState('');
  const [depositWalletId, setDepositWalletId] = useState<string>('');
  const [depositNote, setDepositNote] = useState('');
  const [idempotencyKey, setIdempotencyKey] = useState('');
  const [isDepositing, setIsDepositing] = useState(false);

  const [newStepTitle, setNewStepTitle] = useState('');
  const [isMutatingStep, setIsMutatingStep] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const stepInputId = useId();
  const depositAmountId = useId();
  const depositNoteId = useId();

  useEffect(() => {
    if (!open || !goal) return;
    setErrorMessage(null);
    setNewStepTitle('');
    setDepositOpen(initialOpenDeposit);
    setDepositAmountInput('');
    setDepositNote('');
    setIdempotencyKey(createIdempotencyKey());
    const preferredWallet =
      (goal.walletId && wallets.find((w) => w.id === goal.walletId)) ||
      wallets.find((w) => w.isDefault) ||
      wallets[0];
    setDepositWalletId(preferredWallet?.id ?? '');
  }, [open, goal?.id, initialOpenDeposit, wallets]);

  if (!goal) return null;

  const progress = goal.progressBps / 10000;
  const percentText = `${Math.round(goal.progressBps / 100)}%`;

  const handleToggleStep = async (stepId: string, currentCompleted: boolean) => {
    setErrorMessage(null);
    setIsMutatingStep(true);
    try {
      const updatedStep = await kosFlowApi.updateGoalStep(goal.id, stepId, {
        isCompleted: !currentCompleted,
      });
      onGoalUpdated({
        ...goal,
        steps: goal.steps.map((s) => (s.id === stepId ? updatedStep : s)),
      });
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memperbarui langkah.'
      );
    } finally {
      setIsMutatingStep(false);
    }
  };

  const handleAddStep = async () => {
    const trimmed = newStepTitle.trim();
    if (!trimmed) return;
    setErrorMessage(null);
    setIsMutatingStep(true);
    try {
      const created = await kosFlowApi.createGoalStep(goal.id, {
        title: trimmed,
        sortOrder: goal.steps.length,
      });
      setNewStepTitle('');
      onGoalUpdated({
        ...goal,
        steps: [...goal.steps, created],
      });
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menambahkan langkah.'
      );
    } finally {
      setIsMutatingStep(false);
    }
  };

  const handleDeleteStep = async (stepId: string) => {
    setErrorMessage(null);
    setIsMutatingStep(true);
    try {
      await kosFlowApi.deleteGoalStep(goal.id, stepId);
      onGoalUpdated({
        ...goal,
        steps: goal.steps.filter((s) => s.id !== stepId),
      });
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus langkah.'
      );
    } finally {
      setIsMutatingStep(false);
    }
  };

  const handleDepositSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);
    const amountIdr = parseRupiahInput(depositAmountInput);
    if (amountIdr <= 0) {
      setErrorMessage('Nominal setoran wajib lebih dari Rp0.');
      return;
    }

    setIsDepositing(true);
    try {
      const res = await kosFlowApi.contributeToGoal(
        goal.id,
        {
          amountIdr,
          walletId: depositWalletId || null,
          note: depositNote.trim() || null,
        },
        idempotencyKey
      );
      await refreshAll({ silent: true });
      setDepositOpen(false);
      onClose();
      onContributed(
        'Setoran Target Berhasil',
        `${formatRupiah(amountIdr)} ditambahkan ke target ${res.goal.title}.`,
        res.goal
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyetor dana ke target.'
      );
    } finally {
      setIsDepositing(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={goal.title}
      subtitle={`${goal.areaOfLife}${goal.deadlineDate ? ` • Tenggat ${formatShortDateId(goal.deadlineDate)}` : ''}`}
    >
      <div className="space-y-4">
        {errorMessage && <ErrorBanner message={errorMessage} />}

        {/* Progress Hero */}
        <div className="kf-card space-y-3 rounded-[24px] p-5">
          <div className="flex items-start justify-between gap-2">
            <div>
              <p className="text-[12.5px] font-medium text-[var(--kf-text-secondary)]">
                Dana Terkumpul
              </p>
              <p className="kf-tabular mt-0.5 text-[26px] font-bold leading-tight text-[var(--kf-text-primary)]">
                {formatRupiah(goal.currentAmountIdr, { hidden: isBalanceHidden })}
              </p>
              {goal.targetAmountIdr > 0 && (
                <p className="kf-tabular mt-0.5 text-[12.5px] text-[var(--kf-text-secondary)]">
                  Target {formatRupiah(goal.targetAmountIdr, { hidden: isBalanceHidden })}
                </p>
              )}
            </div>

            <span className="kf-tabular rounded-full bg-[#0A84FF]/12 px-3 py-1 text-[12px] font-bold text-[var(--kf-accent-text)]">
              {percentText}
            </span>
          </div>

          <StripedProgressBar progress={progress} label={`Progres ${goal.title}`} />

          {goal.reward && (
            <div className="kf-inset flex items-center gap-2 rounded-xl px-3 py-2 text-[12.5px] font-medium text-[var(--kf-text-primary)]">
              <Award className="h-4 w-4 shrink-0 text-[var(--kf-accent-text)]" aria-hidden="true" />
              <span>Hadiah: {goal.reward}</span>
            </div>
          )}

          <div className="flex gap-2 pt-1">
            <button
              type="button"
              onClick={() => setDepositOpen((prev) => !prev)}
              className="flex min-h-[46px] flex-1 items-center justify-center rounded-2xl bg-[#006BE6] px-4 text-[14px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-[0.98]"
            >
              {depositOpen ? 'Tutup Form Setor' : 'Setor ke Target'}
            </button>

            <button
              type="button"
              aria-label="Edit target"
              onClick={() => {
                onClose();
                onEditGoal(goal);
              }}
              className="kf-inset flex h-[46px] w-[46px] shrink-0 items-center justify-center rounded-2xl text-[var(--kf-text-primary)]"
            >
              <Pencil className="h-4 w-4" aria-hidden="true" />
            </button>
          </div>
        </div>

        {/* Inline Setor 1-Tap Form */}
        {depositOpen && (
          <form
            onSubmit={handleDepositSubmit}
            className="kf-card space-y-3 rounded-[22px] border border-[#0A84FF]/35 p-4"
            noValidate
          >
            <h3 className="text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
              Setor Dana ke Target
            </h3>

            <div>
              <label
                htmlFor={depositAmountId}
                className="mb-1 block text-[12px] font-semibold text-[var(--kf-text-secondary)]"
              >
                Nominal Setoran
              </label>
              <div className="kf-inset flex h-12 items-center gap-1.5 rounded-xl px-3 focus-within:border-[#0A84FF]">
                <span className="text-[14px] font-semibold text-[var(--kf-text-secondary)]">Rp</span>
                <input
                  id={depositAmountId}
                  type="text"
                  inputMode="numeric"
                  value={depositAmountInput}
                  onChange={(e) => setDepositAmountInput(formatThousandsInput(e.target.value))}
                  placeholder="0"
                  className="kf-tabular w-full bg-transparent text-[16px] font-bold text-[var(--kf-text-primary)] focus:outline-none"
                />
              </div>
            </div>

            <div>
              <p className="mb-1.5 text-[12px] font-semibold text-[var(--kf-text-secondary)]">
                Sumber Dompet
              </p>
              <div className="flex gap-2 overflow-x-auto pb-1">
                <button
                  type="button"
                  onClick={() => setDepositWalletId('')}
                  className={`min-h-[42px] shrink-0 rounded-xl border px-3 text-[12px] font-semibold ${
                    depositWalletId === ''
                      ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                      : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]'
                  }`}
                >
                  Tanpa Dompet
                </button>
                {wallets.map((w) => {
                  const selected = depositWalletId === w.id;
                  const inst = resolveWalletInstitution(w);
                  return (
                    <button
                      key={w.id}
                      type="button"
                      onClick={() => setDepositWalletId(w.id)}
                      className={`flex min-h-[42px] shrink-0 items-center gap-2 rounded-xl border px-3 py-1.5 text-left ${
                        selected
                          ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                          : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)]'
                      }`}
                    >
                      <WalletBrandBadge institution={inst} size="sm" />
                      <span className="text-[12.5px] font-semibold">{w.name}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            <div>
              <label
                htmlFor={depositNoteId}
                className="mb-1 block text-[12px] font-semibold text-[var(--kf-text-secondary)]"
              >
                Catatan (Opsional)
              </label>
              <input
                id={depositNoteId}
                type="text"
                maxLength={500}
                value={depositNote}
                onChange={(e) => setDepositNote(e.target.value)}
                placeholder="Sisihkan gaji bulan ini"
                className="kf-inset h-11 w-full rounded-xl px-3 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>

            <button
              type="submit"
              disabled={isDepositing}
              className="flex h-[46px] w-full items-center justify-center rounded-xl bg-[#0A84FF] text-[15px] font-semibold text-white disabled:opacity-60"
            >
              {isDepositing ? 'Menyimpan...' : 'Simpan Setoran'}
            </button>
          </form>
        )}

        {/* Steps Checklist */}
        <div className="kf-card space-y-3 rounded-[22px] p-4">
          <h3 className="text-[15px] font-semibold text-[var(--kf-text-primary)]">
            Checklist Langkah ({goal.steps.filter((s) => s.isCompleted).length}/{goal.steps.length})
          </h3>

          <div className="flex gap-2">
            <input
              id={stepInputId}
              type="text"
              maxLength={140}
              aria-label="Tambah langkah checklist baru"
              value={newStepTitle}
              onChange={(e) => setNewStepTitle(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault();
                  void handleAddStep();
                }
              }}
              placeholder="Tambah langkah baru..."
              className="kf-inset h-11 min-w-0 flex-1 rounded-xl px-3 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
            />
            <button
              type="button"
              disabled={isMutatingStep || !newStepTitle.trim()}
              onClick={() => void handleAddStep()}
              aria-label="Simpan langkah baru"
              className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#006BE6] text-white disabled:opacity-45"
            >
              <Plus className="h-4 w-4" aria-hidden="true" />
            </button>
          </div>

          {goal.steps.length === 0 ? (
            <p className="text-[13px] text-[var(--kf-text-secondary)]">
              Belum ada langkah checklist untuk target ini.
            </p>
          ) : (
            <ul className="space-y-2">
              {goal.steps.map((step) => (
                <li
                  key={step.id}
                  className="kf-inset flex items-center justify-between gap-2.5 rounded-xl px-3 py-2.5"
                >
                  <button
                    type="button"
                    disabled={isMutatingStep}
                    onClick={() => void handleToggleStep(step.id, step.isCompleted)}
                    className="flex min-w-0 flex-1 items-center gap-2.5 text-left"
                  >
                    <span
                      className={`flex h-5 w-5 shrink-0 items-center justify-center rounded-md border transition-colors ${
                        step.isCompleted
                          ? 'border-[#006BE6] bg-[#006BE6] text-white'
                          : 'border-[var(--kf-text-tertiary)] bg-[var(--kf-bg-card)]'
                      }`}
                      aria-hidden="true"
                    >
                      {step.isCompleted && <Check className="h-3.5 w-3.5" strokeWidth={2.5} />}
                    </span>
                    <span
                      className={`text-[13.5px] font-medium ${
                        step.isCompleted
                          ? 'text-[var(--kf-text-secondary)] line-through'
                          : 'text-[var(--kf-text-primary)]'
                      }`}
                    >
                      {step.title}
                    </span>
                  </button>

                  <button
                    type="button"
                    disabled={isMutatingStep}
                    aria-label={`Hapus langkah ${step.title}`}
                    onClick={() => void handleDeleteStep(step.id)}
                    className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg text-[var(--kf-text-secondary)] hover:text-[var(--kf-danger-text)]"
                  >
                    <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                  </button>
                </li>
              ))}
            </ul>
          )}
        </div>

        {/* Recent Contributions */}
        {goal.contributions.length > 0 && (
          <div className="kf-card space-y-2.5 rounded-[22px] p-4">
            <h3 className="text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
              Riwayat Setoran Terakhir
            </h3>
            <ul className="divide-y divide-[var(--kf-border-subtle)]">
              {goal.contributions.slice(0, 6).map((c) => (
                <li key={c.id} className="flex items-center justify-between gap-2 py-2 first:pt-0 last:pb-0">
                  <div className="min-w-0">
                    <p className="truncate text-[13px] font-semibold text-[var(--kf-text-primary)]">
                      {c.walletName ?? 'Setoran Manual'}
                    </p>
                    <p className="text-[11.5px] text-[var(--kf-text-secondary)]">
                      {formatShortDateId(c.contributedAt)}
                      {c.note ? ` • ${c.note}` : ''}
                    </p>
                  </div>
                  <span className="kf-tabular shrink-0 text-[13.5px] font-bold text-[var(--kf-success-text)]">
                    +{formatRupiah(c.amountIdr, { hidden: isBalanceHidden })}
                  </span>
                </li>
              ))}
            </ul>
          </div>
        )}
      </div>
    </BottomSheet>
  );
}
