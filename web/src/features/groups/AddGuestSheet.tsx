import { useEffect, useId, useState, type FormEvent } from 'react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import type { GroupMemberDTO } from '../../lib/types';

interface AddGuestSheetProps {
  open: boolean;
  groupId: string;
  onClose: () => void;
  onAdded: (guest: GroupMemberDTO) => void;
}

export function AddGuestSheet({ open, groupId, onClose, onAdded }: AddGuestSheetProps) {
  const [displayName, setDisplayName] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const nameId = useId();

  useEffect(() => {
    if (!open) return;
    setDisplayName('');
    setErrorMessage(null);
  }, [open]);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmed = displayName.trim();
    if (!trimmed) {
      setErrorMessage('Nama anggota tamu wajib diisi.');
      return;
    }

    setIsSubmitting(true);
    try {
      const created = await kosFlowApi.addGuestMember(groupId, trimmed);
      onClose();
      onAdded(created);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menambahkan anggota tamu.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Tambah Anggota Tamu"
      subtitle="Tambahkan teman tanpa akun agar tetap ikut terhitung dalam patungan kos."
      footer={
        <button
          type="submit"
          form="add-guest-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting ? 'Menambahkan...' : 'Tambah Tamu'}
        </button>
      }
    >
      <form id="add-guest-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        <div>
          <label
            htmlFor={nameId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Anggota Tamu
          </label>
          <input
            id={nameId}
            type="text"
            maxLength={60}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            placeholder="Contoh: Raka (Kamar 3)"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
