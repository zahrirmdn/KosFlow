import { useEffect, useId, useState, type FormEvent } from 'react';
import { AlertTriangle, Loader2, Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ApiClientError } from '../../lib/api';
import { useAuthStore } from '../../stores/authStore';

interface DeleteAccountSheetProps {
  open: boolean;
  onClose: () => void;
  onError: (message: string) => void;
}

interface UnsettledGroupDetail {
  groupId: string;
  groupName: string;
  netBalanceIdr?: number;
}

export function DeleteAccountSheet({
  open,
  onClose,
  onError,
}: DeleteAccountSheetProps) {
  const { user, deleteAccount } = useAuthStore();
  const confirmInputId = useId();

  const [step, setStep] = useState<'warning' | 'confirm'>('warning');
  const [confirmWord, setConfirmWord] = useState('');
  const [isDeleting, setIsDeleting] = useState(false);
  const [localError, setLocalError] = useState<string | null>(null);
  const [blockedGroups, setBlockedGroups] = useState<UnsettledGroupDetail[]>([]);

  useEffect(() => {
    if (!open) return;
    setStep('warning');
    setConfirmWord('');
    setLocalError(null);
    setBlockedGroups([]);
  }, [open]);

  const canConfirmDelete = confirmWord.trim().toUpperCase() === 'HAPUS';

  async function handleConfirmDelete(event: FormEvent) {
    event.preventDefault();
    if (!canConfirmDelete) {
      setLocalError('Ketik kata HAPUS untuk mengonfirmasi penghapusan akun.');
      return;
    }

    setLocalError(null);
    setBlockedGroups([]);
    setIsDeleting(true);
    try {
      await deleteAccount();
      onClose();
    } catch (err) {
      if (err instanceof ApiClientError) {
        setLocalError(err.message);
        const details = err.details as { unsettledGroups?: UnsettledGroupDetail[] } | undefined;
        if (details?.unsettledGroups && Array.isArray(details.unsettledGroups)) {
          setBlockedGroups(details.unsettledGroups);
        }
        onError(err.message);
      } else {
        const msg = 'Gagal menghapus akun permanen.';
        setLocalError(msg);
        onError(msg);
      }
    } finally {
      setIsDeleting(false);
    }
  }

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Hapus Akun Permanen"
      subtitle="Tindakan ini tidak dapat dibatalkan"
      footer={
        step === 'warning' ? (
          <div className="flex gap-2.5">
            <button
              type="button"
              onClick={onClose}
              className="min-h-[48px] flex-1 rounded-[16px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-4 text-[15px] font-semibold text-[var(--kf-text-primary)]"
            >
              Batalkan
            </button>
            <button
              type="button"
              onClick={() => setStep('confirm')}
              className="min-h-[48px] flex-[1.4] rounded-[16px] bg-[var(--kf-danger-text)] px-4 text-[15px] font-semibold text-white transition hover:opacity-90"
            >
              Saya Mengerti, Lanjutkan
            </button>
          </div>
        ) : (
          <div className="flex gap-2.5">
            <button
              type="button"
              onClick={() => setStep('warning')}
              disabled={isDeleting}
              className="min-h-[48px] flex-1 rounded-[16px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-4 text-[15px] font-semibold text-[var(--kf-text-primary)] disabled:opacity-60"
            >
              Kembali
            </button>
            <button
              type="submit"
              form="delete-account-form"
              disabled={!canConfirmDelete || isDeleting}
              className="flex min-h-[48px] flex-[1.5] items-center justify-center gap-2 rounded-[16px] bg-[var(--kf-danger-text)] px-4 text-[15px] font-semibold text-white transition hover:opacity-90 disabled:opacity-50"
            >
              {isDeleting ? (
                <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
              ) : (
                <Trash2 className="h-4 w-4" aria-hidden="true" />
              )}
              <span>{isDeleting ? 'Menghapus Akun...' : 'Hapus Permanen'}</span>
            </button>
          </div>
        )
      }
    >
      <div className="space-y-4 pb-2">
        {localError && (
          <div
            role="alert"
            className="space-y-2 rounded-[16px] border border-[var(--kf-danger-fill)]/25 bg-[var(--kf-danger-bg)] p-3.5 text-[13px] text-[var(--kf-danger-text)]"
          >
            <p className="font-semibold">{localError}</p>
            {blockedGroups.length > 0 && (
              <ul className="list-disc space-y-1 pl-4 text-[12px]">
                {blockedGroups.map((g) => (
                  <li key={g.groupId}>
                    Grup <span className="font-semibold">{g.groupName}</span> masih memiliki saldo patungan belum lunas.
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}

        {step === 'warning' ? (
          <div className="kf-card space-y-3 rounded-[20px] p-4">
            <div className="flex items-start gap-3">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-2xl bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]">
                <AlertTriangle className="h-5 w-5" aria-hidden="true" />
              </div>
              <div>
                <h3 className="text-[15px] font-semibold text-[var(--kf-text-primary)]">
                  Semua data pribadi akan dihapus permanen
                </h3>
                <p className="mt-0.5 text-[13px] text-[var(--kf-text-secondary)]">
                  Akun {user?.email ?? user?.name} akan dihapus sesuai kebijakan privasi KosFlow.
                </p>
              </div>
            </div>

            <ul className="space-y-2 rounded-[16px] bg-[var(--kf-bg-inset)] p-3.5 text-[13px] text-[var(--kf-text-secondary)]">
              <li>1. Dompet, riwayat transaksi, tagihan rutin, anggaran, dan target tabungan pribadi akan dihapus permanen.</li>
              <li>2. Identitas akun pada grup kos akan dianonimkan dan sesi perangkat langsung dicabut.</li>
              <li>3. Akun hanya dapat dihapus jika seluruh saldo patungan di grup kos sudah lunas (Rp0).</li>
            </ul>
          </div>
        ) : (
          <form id="delete-account-form" onSubmit={handleConfirmDelete} className="space-y-3">
            <div className="kf-card rounded-[20px] p-4">
              <label
                htmlFor={confirmInputId}
                className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
              >
                Ketik <span className="font-bold text-[var(--kf-danger-text)]">HAPUS</span> untuk konfirmasi akhir
              </label>
              <input
                id={confirmInputId}
                type="text"
                autoComplete="off"
                autoCapitalize="characters"
                value={confirmWord}
                onChange={(e) => setConfirmWord(e.target.value)}
                placeholder="HAPUS"
                className="mt-2 min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3.5 text-base font-semibold tracking-wider text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[var(--kf-danger-fill)] focus:outline-none"
              />
              <p className="mt-2 text-[12px] text-[var(--kf-text-secondary)]">
                Setelah dihapus, kamu harus mendaftar ulang jika ingin menggunakan KosFlow kembali.
              </p>
            </div>
          </form>
        )}
      </div>
    </BottomSheet>
  );
}
