import { useEffect, useId, useState, type FormEvent } from 'react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import type { GroupDTO } from '../../lib/types';

interface CreateGroupSheetProps {
  open: boolean;
  defaultDisplayName?: string;
  onClose: () => void;
  onCreated: (group: GroupDTO) => void;
}

export function CreateGroupSheet({
  open,
  defaultDisplayName = '',
  onClose,
  onCreated,
}: CreateGroupSheetProps) {
  const [name, setName] = useState('');
  const [description, setDescription] = useState('');
  const [displayName, setDisplayName] = useState(defaultDisplayName);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const nameId = useId();
  const descId = useId();
  const displayNameId = useId();

  useEffect(() => {
    if (!open) return;
    setName('');
    setDescription('');
    setDisplayName(defaultDisplayName);
    setErrorMessage(null);
  }, [open, defaultDisplayName]);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmedName = name.trim();
    if (!trimmedName) {
      setErrorMessage('Nama grup wajib diisi.');
      return;
    }

    setIsSubmitting(true);
    try {
      const res = await kosFlowApi.createGroup({
        name: trimmedName,
        description: description.trim() || undefined,
        displayName: displayName.trim() || undefined,
      });
      onClose();
      onCreated(res.group);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal membuat grup baru.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Buat Grup Kos"
      subtitle="Kode undangan 6 karakter akan dibuat otomatis untuk teman kos."
      footer={
        <button
          type="submit"
          form="create-group-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting ? 'Membuat Grup...' : 'Buat Grup Sekarang'}
        </button>
      }
    >
      <form id="create-group-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        <div>
          <label
            htmlFor={nameId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Grup
          </label>
          <input
            id={nameId}
            type="text"
            maxLength={80}
            value={name}
            onChange={(e) => setName(e.target.value)}
            placeholder="Contoh: Kos Melati Kamar 1-4"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        <div>
          <label
            htmlFor={descId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Deskripsi Singkat (Opsional)
          </label>
          <input
            id={descId}
            type="text"
            maxLength={300}
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            placeholder="Contoh: Patungan listrik, air galon, dan makan bareng"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        <div>
          <label
            htmlFor={displayNameId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Tampilan Anda di Grup (Opsional)
          </label>
          <input
            id={displayNameId}
            type="text"
            maxLength={60}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            placeholder="Nama panggilan di grup"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
