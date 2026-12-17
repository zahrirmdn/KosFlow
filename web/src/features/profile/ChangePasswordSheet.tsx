import { useEffect, useId, useState, type FormEvent } from 'react';
import { Eye, EyeOff, KeyRound, Loader2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ApiClientError } from '../../lib/api';
import { useAuthStore } from '../../stores/authStore';

interface ChangePasswordSheetProps {
  open: boolean;
  onClose: () => void;
  onSuccess: (message: string) => void;
  onError: (message: string) => void;
}

export function ChangePasswordSheet({
  open,
  onClose,
  onSuccess,
  onError,
}: ChangePasswordSheetProps) {
  const { changePassword } = useAuthStore();

  const currentId = useId();
  const nextId = useId();
  const confirmId = useId();

  const [currentPassword, setCurrentPassword] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [showCurrent, setShowCurrent] = useState(false);
  const [showNew, setShowNew] = useState(false);
  const [isSaving, setIsSaving] = useState(false);
  const [localError, setLocalError] = useState<string | null>(null);

  useEffect(() => {
    if (!open) return;
    setCurrentPassword('');
    setNewPassword('');
    setConfirmPassword('');
    setShowCurrent(false);
    setShowNew(false);
    setLocalError(null);
  }, [open]);

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();
    setLocalError(null);

    if (!currentPassword) {
      setLocalError('Masukkan kata sandi saat ini.');
      return;
    }

    if (newPassword.length < 8 || !/[A-Za-z]/.test(newPassword) || !/\d/.test(newPassword)) {
      setLocalError('Kata sandi baru minimal 8 karakter dan wajib mengandung huruf serta angka.');
      return;
    }

    if (newPassword !== confirmPassword) {
      setLocalError('Konfirmasi kata sandi baru tidak cocok.');
      return;
    }

    if (newPassword === currentPassword) {
      setLocalError('Kata sandi baru harus berbeda dari kata sandi saat ini.');
      return;
    }

    setIsSaving(true);
    try {
      const message = await changePassword({ currentPassword, newPassword });
      onClose();
      onSuccess(message || 'Kata sandi berhasil diperbarui.');
    } catch (err) {
      const msg =
        err instanceof ApiClientError
          ? err.message
          : 'Gagal mengubah kata sandi.';
      setLocalError(msg);
      onError(msg);
    } finally {
      setIsSaving(false);
    }
  }

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Ubah Kata Sandi"
      subtitle="Gunakan minimal 8 karakter dengan kombinasi huruf dan angka"
      footer={
        <div className="flex gap-2.5">
          <button
            type="button"
            onClick={onClose}
            disabled={isSaving}
            className="min-h-[48px] flex-1 rounded-[16px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-4 text-[15px] font-semibold text-[var(--kf-text-primary)] transition hover:opacity-90 disabled:opacity-60"
          >
            Batal
          </button>
          <button
            type="submit"
            form="change-password-form"
            disabled={isSaving}
            className="flex min-h-[48px] flex-[1.5] items-center justify-center gap-2 rounded-[16px] bg-[#006BE6] px-4 text-[15px] font-semibold text-white transition hover:bg-[#005CC7] disabled:opacity-60"
          >
            {isSaving ? (
              <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
            ) : (
              <KeyRound className="h-4 w-4" aria-hidden="true" />
            )}
            <span>{isSaving ? 'Memperbarui...' : 'Simpan Sandi Baru'}</span>
          </button>
        </div>
      }
    >
      <form id="change-password-form" onSubmit={handleSubmit} className="space-y-4 pb-2">
        {localError && (
          <div
            role="alert"
            className="rounded-[14px] border border-[var(--kf-danger-fill)]/25 bg-[var(--kf-danger-bg)] px-3.5 py-2.5 text-[13px] font-medium text-[var(--kf-danger-text)]"
          >
            {localError}
          </div>
        )}

        <div className="space-y-1.5">
          <label
            htmlFor={currentId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Kata Sandi Lama
          </label>
          <div className="relative">
            <input
              id={currentId}
              type={showCurrent ? 'text' : 'password'}
              autoComplete="current-password"
              required
              value={currentPassword}
              onChange={(e) => setCurrentPassword(e.target.value)}
              placeholder="Masukkan kata sandi saat ini"
              className="min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] pl-3.5 pr-12 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
            />
            <button
              type="button"
              onClick={() => setShowCurrent((prev) => !prev)}
              aria-label={showCurrent ? 'Sembunyikan kata sandi lama' : 'Lihat kata sandi lama'}
              className="absolute right-1.5 top-1/2 flex h-10 w-10 -translate-y-1/2 items-center justify-center rounded-full text-[var(--kf-text-secondary)] hover:bg-[var(--kf-bg-inset)]"
            >
              {showCurrent ? (
                <EyeOff className="h-4 w-4" aria-hidden="true" />
              ) : (
                <Eye className="h-4 w-4" aria-hidden="true" />
              )}
            </button>
          </div>
        </div>

        <div className="space-y-1.5">
          <label
            htmlFor={nextId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Kata Sandi Baru
          </label>
          <div className="relative">
            <input
              id={nextId}
              type={showNew ? 'text' : 'password'}
              autoComplete="new-password"
              required
              value={newPassword}
              onChange={(e) => setNewPassword(e.target.value)}
              placeholder="Minimal 8 karakter, huruf dan angka"
              className="min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] pl-3.5 pr-12 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
            />
            <button
              type="button"
              onClick={() => setShowNew((prev) => !prev)}
              aria-label={showNew ? 'Sembunyikan kata sandi baru' : 'Lihat kata sandi baru'}
              className="absolute right-1.5 top-1/2 flex h-10 w-10 -translate-y-1/2 items-center justify-center rounded-full text-[var(--kf-text-secondary)] hover:bg-[var(--kf-bg-inset)]"
            >
              {showNew ? (
                <EyeOff className="h-4 w-4" aria-hidden="true" />
              ) : (
                <Eye className="h-4 w-4" aria-hidden="true" />
              )}
            </button>
          </div>
        </div>

        <div className="space-y-1.5">
          <label
            htmlFor={confirmId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Konfirmasi Kata Sandi Baru
          </label>
          <input
            id={confirmId}
            type={showNew ? 'text' : 'password'}
            autoComplete="new-password"
            required
            value={confirmPassword}
            onChange={(e) => setConfirmPassword(e.target.value)}
            placeholder="Ketik ulang kata sandi baru"
            className="min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-3.5 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
        </div>
      </form>
    </BottomSheet>
  );
}
