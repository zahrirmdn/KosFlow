import { useEffect, useId, useRef, useState, type ChangeEvent, type FormEvent } from 'react';
import { Camera, Loader2, Trash2 } from 'lucide-react';
import { AvatarBadge } from '../../components/ui/AvatarBadge';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ApiClientError } from '../../lib/api';
import { compressAvatarDataUrl } from '../../lib/imageCompress';
import { useAuthStore } from '../../stores/authStore';

interface EditProfileSheetProps {
  open: boolean;
  onClose: () => void;
  onSuccess: (message: string) => void;
  onError: (message: string) => void;
}

export function EditProfileSheet({
  open,
  onClose,
  onSuccess,
  onError,
}: EditProfileSheetProps) {
  const { user, updateProfile } = useAuthStore();

  const nameId = useId();
  const phoneId = useId();
  const paymentId = useId();
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const [displayName, setDisplayName] = useState('');
  const [phoneNumber, setPhoneNumber] = useState('');
  const [paymentAccountInfo, setPaymentAccountInfo] = useState('');
  const [avatarUrl, setAvatarUrl] = useState<string | null>(null);
  const [isCompressingPhoto, setIsCompressingPhoto] = useState(false);
  const [isSaving, setIsSaving] = useState(false);
  const [localError, setLocalError] = useState<string | null>(null);

  useEffect(() => {
    if (!open || !user) return;
    setDisplayName(user.name ?? '');
    setPhoneNumber(user.phoneNumber ?? '');
    setPaymentAccountInfo(user.paymentAccountInfo ?? '');
    setAvatarUrl(user.avatarUrl ?? null);
    setLocalError(null);
  }, [open, user]);

  async function handleSelectPhoto(event: ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;

    setLocalError(null);
    setIsCompressingPhoto(true);
    try {
      const compressedDataUrl = await compressAvatarDataUrl(file);
      setAvatarUrl(compressedDataUrl);
    } catch (err) {
      setLocalError(
        err instanceof Error ? err.message : 'Gagal memproses foto profil.'
      );
    } finally {
      setIsCompressingPhoto(false);
    }
  }

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();
    setLocalError(null);

    const trimmedName = displayName.trim();
    if (trimmedName.length < 2) {
      setLocalError('Nama lengkap minimal 2 karakter.');
      return;
    }

    const trimmedPhone = phoneNumber.trim();
    if (trimmedPhone.length > 0 && !/^[+\d][\d\s-]{5,31}$/.test(trimmedPhone)) {
      setLocalError('Format nomor WhatsApp tidak valid (contoh: 081234567890).');
      return;
    }

    setIsSaving(true);
    try {
      await updateProfile({
        displayName: trimmedName,
        phoneNumber: trimmedPhone.length > 0 ? trimmedPhone : null,
        paymentAccountInfo:
          paymentAccountInfo.trim().length > 0 ? paymentAccountInfo.trim() : null,
        avatarUrl,
      });
      onClose();
      onSuccess('Profil kamu berhasil diperbarui.');
    } catch (err) {
      const msg =
        err instanceof ApiClientError
          ? err.message
          : 'Gagal menyimpan perubahan profil.';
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
      title="Edit Profil"
      subtitle="Perbarui foto, nama, dan info kontak untuk teman kos"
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
            form="edit-profile-form"
            disabled={isSaving || isCompressingPhoto}
            className="flex min-h-[48px] flex-[1.5] items-center justify-center gap-2 rounded-[16px] bg-[#006BE6] px-4 text-[15px] font-semibold text-white transition hover:bg-[#005CC7] disabled:opacity-60"
          >
            {isSaving && <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />}
            <span>{isSaving ? 'Menyimpan...' : 'Simpan Profil'}</span>
          </button>
        </div>
      }
    >
      <form id="edit-profile-form" onSubmit={handleSubmit} className="space-y-4 pb-2">
        {localError && (
          <div
            role="alert"
            className="rounded-[14px] border border-[var(--kf-danger-fill)]/25 bg-[var(--kf-danger-bg)] px-3.5 py-2.5 text-[13px] font-medium text-[var(--kf-danger-text)]"
          >
            {localError}
          </div>
        )}

        {/* Avatar uploader */}
        <div className="kf-card flex flex-col items-center gap-3 rounded-[20px] p-4">
          <AvatarBadge
            key={avatarUrl ?? 'initials'}
            name={displayName || user?.name || 'User'}
            avatarUrl={avatarUrl}
            size={84}
          />
          <input
            ref={fileInputRef}
            type="file"
            accept="image/*"
            onChange={handleSelectPhoto}
            className="sr-only"
            aria-label="Pilih foto profil"
          />
          <div className="flex flex-wrap items-center justify-center gap-2">
            <button
              type="button"
              onClick={() => fileInputRef.current?.click()}
              disabled={isCompressingPhoto || isSaving}
              className="flex min-h-[44px] items-center gap-1.5 rounded-full bg-[#006BE6] px-4 text-[13px] font-semibold text-white transition hover:bg-[#005CC7] disabled:opacity-60"
            >
              {isCompressingPhoto ? (
                <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
              ) : (
                <Camera className="h-4 w-4" aria-hidden="true" />
              )}
              <span>{avatarUrl ? 'Ganti Foto' : 'Unggah Foto'}</span>
            </button>
            {avatarUrl && (
              <button
                type="button"
                onClick={() => setAvatarUrl(null)}
                disabled={isCompressingPhoto || isSaving}
                className="flex min-h-[44px] items-center gap-1.5 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3.5 text-[13px] font-semibold text-[var(--kf-danger-text)] transition hover:opacity-85 disabled:opacity-60"
              >
                <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                <span>Hapus Foto</span>
              </button>
            )}
          </div>
          <p className="text-center text-[11px] text-[var(--kf-text-secondary)]">
            Foto otomatis diperkecil hingga maksimal 256x256 px agar cepat dimuat.
          </p>
        </div>

        {/* Display Name */}
        <div className="space-y-1.5">
          <label
            htmlFor={nameId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Nama Lengkap
          </label>
          <input
            id={nameId}
            type="text"
            required
            maxLength={80}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            placeholder="Contoh: Zahri Ramadhan"
            className="min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-3.5 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
        </div>

        {/* WhatsApp Number */}
        <div className="space-y-1.5">
          <label
            htmlFor={phoneId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Nomor WhatsApp (Opsional)
          </label>
          <input
            id={phoneId}
            type="tel"
            inputMode="tel"
            maxLength={32}
            value={phoneNumber}
            onChange={(e) => setPhoneNumber(e.target.value)}
            placeholder="Contoh: 081234567890"
            className="min-h-[48px] w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-3.5 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
        </div>

        {/* Payment Account Info */}
        <div className="space-y-1.5">
          <label
            htmlFor={paymentId}
            className="block text-[13px] font-semibold text-[var(--kf-text-primary)]"
          >
            Info Rekening / QRIS Transfer (Opsional)
          </label>
          <textarea
            id={paymentId}
            rows={2}
            maxLength={240}
            value={paymentAccountInfo}
            onChange={(e) => setPaymentAccountInfo(e.target.value)}
            placeholder="Contoh: BCA 1234567890 a.n. Zahri / GoPay 0812..."
            className="w-full rounded-[14px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-3.5 py-2.5 text-base text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
          <p className="text-[11px] text-[var(--kf-text-secondary)]">
            Membantu teman grup melihat tujuan transfer saat melunasi patungan.
          </p>
        </div>
      </form>
    </BottomSheet>
  );
}
