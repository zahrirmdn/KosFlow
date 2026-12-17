import { useEffect, useId, useState, type FormEvent } from 'react';
import { Plus, Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatThousandsInput, parseRupiahInput } from '../../lib/format';
import type { FinancialGoalDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';

interface GoalFormSheetProps {
  open: boolean;
  editingGoal: FinancialGoalDTO | null;
  onClose: () => void;
  onSaved: (title: string, message: string) => void;
  onDeleted?: (title: string, message: string) => void;
}

const AREA_OF_LIFE_OPTIONS = [
  'Keuangan',
  'Karier',
  'Gaya Hidup',
  'Pendidikan',
  'Kesehatan',
];

export function GoalFormSheet({
  open,
  editingGoal,
  onClose,
  onSaved,
  onDeleted,
}: GoalFormSheetProps) {
  const { wallets, refreshAll } = useFinanceStore();

  const [areaOfLife, setAreaOfLife] = useState('Keuangan');
  const [title, setTitle] = useState('');
  const [targetInput, setTargetInput] = useState('');
  const [deadlineDate, setDeadlineDate] = useState('');
  const [reward, setReward] = useState('');
  const [walletId, setWalletId] = useState('');
  const [initialSteps, setInitialSteps] = useState<string[]>([]);
  const [newStepDraft, setNewStepDraft] = useState('');
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const titleId = useId();
  const targetId = useId();
  const deadlineId = useId();
  const rewardId = useId();
  const walletSelectId = useId();
  const stepDraftId = useId();

  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    setConfirmDelete(false);
    setNewStepDraft('');

    if (editingGoal) {
      setAreaOfLife(editingGoal.areaOfLife || 'Keuangan');
      setTitle(editingGoal.title);
      setTargetInput(
        editingGoal.targetAmountIdr > 0
          ? formatThousandsInput(String(editingGoal.targetAmountIdr))
          : ''
      );
      setDeadlineDate(editingGoal.deadlineDate ? editingGoal.deadlineDate.slice(0, 10) : '');
      setReward(editingGoal.reward ?? '');
      setWalletId(editingGoal.walletId ?? '');
      setInitialSteps([]);
    } else {
      setAreaOfLife('Keuangan');
      setTitle('');
      setTargetInput('');
      setDeadlineDate('');
      setReward('');
      setWalletId('');
      setInitialSteps([]);
    }
  }, [open, editingGoal]);

  const handleAddInitialStep = () => {
    const trimmed = newStepDraft.trim();
    if (!trimmed) return;
    setInitialSteps((prev) => [...prev, trimmed]);
    setNewStepDraft('');
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmedTitle = title.trim();
    if (!trimmedTitle) {
      setErrorMessage('Nama target wajib diisi.');
      return;
    }

    const targetAmountIdr = parseRupiahInput(targetInput);
    const isoDeadline = deadlineDate
      ? new Date(`${deadlineDate}T12:00:00.000Z`).toISOString()
      : null;

    setIsSubmitting(true);
    try {
      if (editingGoal) {
        const updated = await kosFlowApi.updateGoal(editingGoal.id, {
          areaOfLife,
          title: trimmedTitle,
          targetAmountIdr,
          deadlineDate: isoDeadline,
          reward: reward.trim() || null,
          walletId: walletId || null,
        });
        await refreshAll({ silent: true });
        onClose();
        onSaved('Target Diperbarui', `Detail target ${updated.title} berhasil disimpan.`);
      } else {
        const created = await kosFlowApi.createGoal({
          areaOfLife,
          title: trimmedTitle,
          targetAmountIdr,
          deadlineDate: isoDeadline,
          reward: reward.trim() || null,
          walletId: walletId || null,
          steps:
            initialSteps.length > 0
              ? initialSteps.map((s, idx) => ({ title: s, sortOrder: idx }))
              : undefined,
        });
        await refreshAll({ silent: true });
        onClose();
        onSaved('Target Dibuat', `Target ${created.title} siap dicapai.`);
      }
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan target.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleDelete = async () => {
    if (!editingGoal) return;
    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      await kosFlowApi.deleteGoal(editingGoal.id);
      await refreshAll({ silent: true });
      onClose();
      onDeleted?.('Target Dihapus', `Target ${editingGoal.title} telah dihapus.`);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus target.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={editingGoal ? 'Edit Target' : 'Tambah Target Baru'}
      subtitle="Tetapkan tujuan keuangan atau pencapaian pribadi beserta langkahnya."
      footer={
        <button
          type="submit"
          form="goal-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting
            ? 'Menyimpan...'
            : editingGoal
              ? 'Simpan Perubahan'
              : 'Buat Target'}
        </button>
      }
    >
      <form id="goal-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        <div>
          <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
            Area Kehidupan
          </p>
          <div className="flex flex-wrap gap-2">
            {AREA_OF_LIFE_OPTIONS.map((area) => {
              const selected = areaOfLife === area;
              return (
                <button
                  key={area}
                  type="button"
                  onClick={() => setAreaOfLife(area)}
                  className={`min-h-[38px] rounded-full border px-3.5 text-[12.5px] font-semibold transition-colors ${
                    selected
                      ? 'border-[#006BE6] bg-[#006BE6] text-white'
                      : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                  }`}
                >
                  {area}
                </button>
              );
            })}
          </div>
        </div>

        <div>
          <label
            htmlFor={titleId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Target
          </label>
          <input
            id={titleId}
            type="text"
            maxLength={140}
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="Contoh: Dana Darurat 6 Bulan"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        <div className="grid grid-cols-2 gap-3">
          <div>
            <label
              htmlFor={targetId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Target Nominal
            </label>
            <div className="kf-card flex h-12 items-center gap-1.5 rounded-[14px] px-3 focus-within:border-[#0A84FF]">
              <span className="text-[14px] font-semibold text-[var(--kf-text-secondary)]">Rp</span>
              <input
                id={targetId}
                type="text"
                inputMode="numeric"
                value={targetInput}
                onChange={(e) => setTargetInput(formatThousandsInput(e.target.value))}
                placeholder="0"
                className="kf-tabular w-full bg-transparent text-[16px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
              />
            </div>
          </div>

          <div>
            <label
              htmlFor={deadlineId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Tenggat (Opsional)
            </label>
            <input
              id={deadlineId}
              type="date"
              value={deadlineDate}
              onChange={(e) => setDeadlineDate(e.target.value)}
              className="kf-card h-12 w-full rounded-[14px] px-3 text-[16px] text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
            />
          </div>
        </div>

        <div>
          <label
            htmlFor={rewardId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Hadiah / Apresiasi (Opsional)
          </label>
          <input
            id={rewardId}
            type="text"
            maxLength={140}
            value={reward}
            onChange={(e) => setReward(e.target.value)}
            placeholder="Contoh: Liburan akhir pekan"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
        </div>

        {wallets.length > 0 && (
          <div>
            <label
              htmlFor={walletSelectId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Dompet Sumber Default (Opsional)
            </label>
            <select
              id={walletSelectId}
              value={walletId}
              onChange={(e) => setWalletId(e.target.value)}
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] font-medium text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
            >
              <option value="">Pilih saat setor</option>
              {wallets.map((w) => (
                <option key={w.id} value={w.id}>
                  {w.name}
                </option>
              ))}
            </select>
          </div>
        )}

        {/* Initial Steps (Create Mode) */}
        {!editingGoal && (
          <div className="space-y-2">
            <label
              htmlFor={stepDraftId}
              className="block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Langkah Awal Checklist (Opsional)
            </label>
            <div className="flex gap-2">
              <input
                id={stepDraftId}
                type="text"
                maxLength={140}
                value={newStepDraft}
                onChange={(e) => setNewStepDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.preventDefault();
                    handleAddInitialStep();
                  }
                }}
                placeholder="Tambah langkah..."
                className="kf-card h-11 min-w-0 flex-1 rounded-xl px-3 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
              />
              <button
                type="button"
                onClick={handleAddInitialStep}
                aria-label="Tambah langkah awal"
                className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl bg-[#006BE6] text-white"
              >
                <Plus className="h-4 w-4" aria-hidden="true" />
              </button>
            </div>
            {initialSteps.length > 0 && (
              <ul className="space-y-1.5">
                {initialSteps.map((step, idx) => (
                  <li
                    key={`${step}-${idx}`}
                    className="kf-inset flex items-center justify-between gap-2 rounded-xl px-3 py-2 text-[13px]"
                  >
                    <span className="truncate text-[var(--kf-text-primary)]">{step}</span>
                    <button
                      type="button"
                      aria-label={`Hapus langkah ${step}`}
                      onClick={() =>
                        setInitialSteps((prev) => prev.filter((_, i) => i !== idx))
                      }
                      className="text-[var(--kf-danger-text)]"
                    >
                      <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}

        {editingGoal && (
          <div className="pt-1">
            {!confirmDelete ? (
              <button
                type="button"
                onClick={() => setConfirmDelete(true)}
                className="flex h-[46px] w-full items-center justify-center gap-2 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] text-[14px] font-semibold text-[var(--kf-danger-text)]"
              >
                <Trash2 className="h-4 w-4" aria-hidden="true" />
                <span>Hapus Target</span>
              </button>
            ) : (
              <div className="rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-3.5">
                <p className="text-[13px] font-medium text-[var(--kf-text-primary)]">
                  Hapus target {editingGoal.title} beserta seluruh checklist langkahnya?
                </p>
                <div className="mt-2.5 flex gap-2">
                  <button
                    type="button"
                    disabled={isSubmitting}
                    onClick={() => void handleDelete()}
                    className="flex min-h-[40px] flex-1 items-center justify-center rounded-xl bg-[#DC2626] text-[13px] font-semibold text-white"
                  >
                    Ya, Hapus
                  </button>
                  <button
                    type="button"
                    disabled={isSubmitting}
                    onClick={() => setConfirmDelete(false)}
                    className="kf-card flex min-h-[40px] flex-1 items-center justify-center rounded-xl text-[13px] font-semibold text-[var(--kf-text-primary)]"
                  >
                    Batal
                  </button>
                </div>
              </div>
            )}
          </div>
        )}

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
