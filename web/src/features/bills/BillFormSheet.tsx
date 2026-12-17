import { useEffect, useId, useMemo, useState, type FormEvent } from 'react';
import { Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatThousandsInput, parseRupiahInput } from '../../lib/format';
import type { RecurringBillDTO, RecurringBillType } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';

interface BillFormSheetProps {
  open: boolean;
  editingBill: RecurringBillDTO | null;
  onClose: () => void;
  onSaved: (title: string, message: string) => void;
}

export function BillFormSheet({
  open,
  editingBill,
  onClose,
  onSaved,
}: BillFormSheetProps) {
  const { categories, wallets, refreshAll } = useFinanceStore();

  const [billType, setBillType] = useState<RecurringBillType>('bill');
  const [title, setTitle] = useState('');
  const [amountInput, setAmountInput] = useState('');
  const [dueDay, setDueDay] = useState('1');
  const [categoryId, setCategoryId] = useState('');
  const [walletId, setWalletId] = useState<string>('');
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const titleId = useId();
  const amountId = useId();
  const dueDayId = useId();
  const categorySelectId = useId();
  const walletSelectId = useId();

  const expenseCategories = useMemo(
    () => categories.filter((c) => c.type === 'expense'),
    [categories]
  );

  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    setConfirmDelete(false);

    if (editingBill) {
      setBillType(editingBill.billType);
      setTitle(editingBill.title);
      setAmountInput(formatThousandsInput(String(editingBill.amountIdr)));
      setDueDay(String(editingBill.dueDay));
      setCategoryId(editingBill.categoryId);
      setWalletId(editingBill.walletId ?? '');
    } else {
      setBillType('bill');
      setTitle('');
      setAmountInput('');
      setDueDay('1');
      const defaultCat =
        expenseCategories.find((c) => c.bucket === 'bill') ?? expenseCategories[0];
      setCategoryId(defaultCat?.categoryId ?? '');
      const defaultWallet = wallets.find((w) => w.isDefault) ?? wallets[0];
      setWalletId(defaultWallet?.id ?? '');
    }
  }, [open, editingBill, expenseCategories, wallets]);

  const handleTypeSwitch = (nextType: RecurringBillType) => {
    setBillType(nextType);
    if (!editingBill) {
      const targetBucket = nextType === 'debt' ? 'debt' : 'bill';
      const match = expenseCategories.find((c) => c.bucket === targetBucket);
      if (match) setCategoryId(match.categoryId);
    }
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmedTitle = title.trim();
    const amountIdr = parseRupiahInput(amountInput);
    const parsedDueDay = Number.parseInt(dueDay, 10);

    if (!trimmedTitle) {
      setErrorMessage('Nama tagihan wajib diisi.');
      return;
    }
    if (amountIdr <= 0) {
      setErrorMessage('Nominal tagihan wajib lebih dari Rp0.');
      return;
    }
    if (!Number.isInteger(parsedDueDay) || parsedDueDay < 1 || parsedDueDay > 31) {
      setErrorMessage('Tanggal jatuh tempo harus antara 1 sampai 31.');
      return;
    }
    if (!categoryId) {
      setErrorMessage('Pilih kategori tagihan.');
      return;
    }

    setIsSubmitting(true);
    try {
      if (editingBill) {
        const updated = await kosFlowApi.updateBill(editingBill.id, {
          title: trimmedTitle,
          billType,
          amountIdr,
          dueDay: parsedDueDay,
          categoryId,
          walletId: walletId || null,
        });
        await refreshAll({ silent: true });
        onClose();
        onSaved('Tagihan Diperbarui', `Perubahan pada ${updated.title} berhasil disimpan.`);
      } else {
        const created = await kosFlowApi.createBill({
          title: trimmedTitle,
          billType,
          amountIdr,
          dueDay: parsedDueDay,
          categoryId,
          walletId: walletId || null,
        });
        await refreshAll({ silent: true });
        onClose();
        onSaved('Tagihan Ditambahkan', `${created.title} berhasil dijadwalkan setiap tanggal ${created.dueDay}.`);
      }
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan tagihan.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleDelete = async () => {
    if (!editingBill) return;
    setErrorMessage(null);
    setIsSubmitting(true);
    try {
      await kosFlowApi.deleteBill(editingBill.id);
      await refreshAll({ silent: true });
      onClose();
      onSaved('Tagihan Dihapus', `${editingBill.title} dinonaktifkan dari daftar tagihan.`);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus tagihan.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={editingBill ? 'Edit Tagihan' : 'Tambah Tagihan / Cicilan'}
      subtitle="Atur pengingat rutin bulanan agar pembayaran tidak terlewat."
      footer={
        <button
          type="submit"
          form="bill-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting
            ? 'Menyimpan...'
            : editingBill
              ? 'Simpan Perubahan'
              : 'Simpan Tagihan'}
        </button>
      }
    >
      <form id="bill-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        <div
          role="tablist"
          aria-label="Jenis tagihan"
          className="grid grid-cols-2 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
        >
          {(
            [
              { id: 'bill', label: 'Tagihan' },
              { id: 'debt', label: 'Cicilan / Utang' },
            ] as Array<{ id: RecurringBillType; label: string }>
          ).map((opt) => {
            const active = billType === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => handleTypeSwitch(opt.id)}
                className={`h-10 rounded-full text-[13.5px] transition-all ${
                  active
                    ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
                    : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>

        <div>
          <label
            htmlFor={titleId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Tagihan
          </label>
          <input
            id={titleId}
            type="text"
            maxLength={120}
            value={title}
            onChange={(e) => setTitle(e.target.value)}
            placeholder="Contoh: Sewa Kamar Kos"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        <div className="grid grid-cols-2 gap-3">
          <div>
            <label
              htmlFor={amountId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Nominal (IDR)
            </label>
            <div className="kf-card flex h-12 items-center gap-1.5 rounded-[14px] px-3 focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
              <span className="text-[14px] font-semibold text-[var(--kf-text-secondary)]">Rp</span>
              <input
                id={amountId}
                type="text"
                inputMode="numeric"
                value={amountInput}
                onChange={(e) => setAmountInput(formatThousandsInput(e.target.value))}
                placeholder="0"
                className="kf-tabular w-full bg-transparent text-[16px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
              />
            </div>
          </div>

          <div>
            <label
              htmlFor={dueDayId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Tgl Jatuh Tempo
            </label>
            <input
              id={dueDayId}
              type="number"
              min={1}
              max={31}
              inputMode="numeric"
              value={dueDay}
              onChange={(e) => setDueDay(e.target.value.replace(/\D/g, '').slice(0, 2))}
              className="kf-card kf-tabular h-12 w-full rounded-[14px] px-3.5 text-[16px] font-semibold text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>
        </div>

        <div>
          <label
            htmlFor={categorySelectId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Kategori
          </label>
          <select
            id={categorySelectId}
            value={categoryId}
            onChange={(e) => setCategoryId(e.target.value)}
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] font-medium text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
          >
            {expenseCategories.map((cat) => (
              <option key={cat.categoryId} value={cat.categoryId}>
                {cat.categoryName}
              </option>
            ))}
          </select>
        </div>

        <div>
          <label
            htmlFor={walletSelectId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Dompet Utama Pembayar (Opsional)
          </label>
          <select
            id={walletSelectId}
            value={walletId}
            onChange={(e) => setWalletId(e.target.value)}
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] font-medium text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
          >
            <option value="">Pilih saat membayar</option>
            {wallets.map((w) => (
              <option key={w.id} value={w.id}>
                {w.name}
              </option>
            ))}
          </select>
        </div>

        {editingBill && (
          <div className="pt-1">
            {!confirmDelete ? (
              <button
                type="button"
                onClick={() => setConfirmDelete(true)}
                className="flex h-[46px] w-full items-center justify-center gap-2 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] text-[14px] font-semibold text-[var(--kf-danger-text)]"
              >
                <Trash2 className="h-4 w-4" aria-hidden="true" />
                <span>Hapus Tagihan</span>
              </button>
            ) : (
              <div className="rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-3.5">
                <p className="text-[13px] font-medium text-[var(--kf-text-primary)]">
                  Nonaktifkan tagihan {editingBill.title}? Riwayat pembayaran sebelumnya tetap tersimpan.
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
