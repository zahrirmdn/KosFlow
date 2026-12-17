import { useEffect, useId, useMemo, useState, type FormEvent } from 'react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, createIdempotencyKey } from '../../lib/api';
import { resolveCategoryIcon } from '../../lib/categories';
import {
  formatRupiah,
  formatThousandsInput,
  getTodayDateInputValue,
  isoFromDateInput,
  parseRupiahInput,
} from '../../lib/format';
import { resolveWalletInstitution } from '../../lib/institutions';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

export type PersonalTxType = 'expense' | 'income' | 'transfer';

interface TransactionFormSheetProps {
  open: boolean;
  initialType?: PersonalTxType;
  initialWalletId?: string;
  onClose: () => void;
  onSuccess: (title: string, message: string) => void;
}

const TX_TYPE_OPTIONS: Array<{ id: PersonalTxType; label: string }> = [
  { id: 'expense', label: 'Pengeluaran' },
  { id: 'income', label: 'Pemasukan' },
  { id: 'transfer', label: 'Transfer' },
];

const QUICK_AMOUNT_CHIPS = [
  { label: '10rb', amount: 10_000 },
  { label: '25rb', amount: 25_000 },
  { label: '50rb', amount: 50_000 },
  { label: '100rb', amount: 100_000 },
];

export function TransactionFormSheet({
  open,
  initialType = 'expense',
  initialWalletId,
  onClose,
  onSuccess,
}: TransactionFormSheetProps) {
  const { wallets, categories, createTransaction } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [txType, setTxType] = useState<PersonalTxType>(initialType);
  const [amountInput, setAmountInput] = useState('');
  const [walletId, setWalletId] = useState('');
  const [toWalletId, setToWalletId] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [dateInput, setDateInput] = useState(getTodayDateInputValue);
  const [note, setNote] = useState('');
  const [idempotencyKey, setIdempotencyKey] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const amountId = useId();
  const dateId = useId();
  const noteId = useId();

  const filteredCategories = useMemo(() => {
    if (txType === 'transfer') return [];
    const targetType = txType === 'income' ? 'income' : 'expense';
    return categories.filter((c) => c.type === targetType);
  }, [categories, txType]);

  useEffect(() => {
    if (!open) return;
    setTxType(initialType);
    setAmountInput('');
    setNote('');
    setDateInput(getTodayDateInputValue());
    setErrorMessage(null);
    setIdempotencyKey(createIdempotencyKey());

    const defaultWallet =
      (initialWalletId && wallets.find((w) => w.id === initialWalletId)) ||
      wallets.find((w) => w.isDefault) ||
      wallets[0];
    const resolvedSourceId = defaultWallet?.id ?? '';
    setWalletId(resolvedSourceId);

    const otherWallet = wallets.find((w) => w.id !== resolvedSourceId);
    setToWalletId(otherWallet?.id ?? '');
  }, [open, initialType, initialWalletId, wallets]);

  useEffect(() => {
    if (!open || txType === 'transfer') {
      setCategoryId('');
      return;
    }
    if (filteredCategories.length === 0) {
      setCategoryId('');
      return;
    }
    const stillValid = filteredCategories.some((c) => c.categoryId === categoryId);
    if (!stillValid) {
      setCategoryId(filteredCategories[0]!.categoryId);
    }
  }, [open, txType, filteredCategories, categoryId]);

  const parsedAmountIdr = parseRupiahInput(amountInput);

  const handleSelectSourceWallet = (nextId: string) => {
    setWalletId(nextId);
    if (txType === 'transfer' && toWalletId === nextId) {
      const other = wallets.find((w) => w.id !== nextId);
      setToWalletId(other?.id ?? '');
    }
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (wallets.length === 0) {
      setErrorMessage('Tambahkan minimal satu dompet terlebih dahulu sebelum mencatat transaksi.');
      return;
    }
    if (parsedAmountIdr <= 0) {
      setErrorMessage('Masukkan nominal Rupiah lebih dari 0.');
      return;
    }
    if (!walletId) {
      setErrorMessage('Pilih dompet terlebih dahulu.');
      return;
    }
    if (txType === 'transfer') {
      if (wallets.length < 2) {
        setErrorMessage('Minimal perlu 2 dompet aktif untuk melakukan transfer.');
        return;
      }
      if (!toWalletId || toWalletId === walletId) {
        setErrorMessage('Pilih dompet tujuan yang berbeda dari dompet asal.');
        return;
      }
    }

    setIsSubmitting(true);
    try {
      const trimmedNote = note.trim();
      await createTransaction(
        {
          type: txType,
          walletId,
          toWalletId: txType === 'transfer' ? toWalletId : undefined,
          categoryId: txType !== 'transfer' && categoryId ? categoryId : undefined,
          totalAmountIdr: parsedAmountIdr,
          note: trimmedNote.length > 0 ? trimmedNote : undefined,
          occurredAt: isoFromDateInput(dateInput),
          source: 'app',
        },
        idempotencyKey
      );

      onClose();
      const label =
        txType === 'income'
          ? 'Pemasukan Dicatat'
          : txType === 'transfer'
            ? 'Transfer Berhasil'
            : 'Pengeluaran Dicatat';
      onSuccess(label, `${formatRupiah(parsedAmountIdr)} berhasil disimpan ke dompet Anda.`);
    } catch (err) {
      if (err instanceof ApiClientError) {
        setErrorMessage(err.message);
      } else {
        setErrorMessage('Gagal menyimpan transaksi. Silakan coba lagi.');
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Catat Transaksi"
      subtitle="Nominal wajib bilangan bulat Rupiah tanpa desimal."
      footer={
        <button
          type="submit"
          form="transaction-form"
          disabled={isSubmitting || wallets.length === 0}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting ? 'Menyimpan...' : 'Simpan Transaksi'}
        </button>
      }
    >
      <form id="transaction-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        {/* Type Segmented Control */}
        <div
          role="tablist"
          aria-label="Jenis transaksi"
          className="grid grid-cols-3 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
        >
          {TX_TYPE_OPTIONS.map((opt) => {
            const active = txType === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => {
                  setTxType(opt.id);
                  setErrorMessage(null);
                }}
                className={`h-10 rounded-full text-[13px] transition-all ${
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

        {/* Hero Nominal Input */}
        <div className="kf-card rounded-[22px] p-4">
          <label
            htmlFor={amountId}
            className="block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nominal
          </label>
          <div className="mt-1.5 flex items-baseline gap-1.5">
            <span className="text-[24px] font-bold text-[var(--kf-text-secondary)]">Rp</span>
            <input
              id={amountId}
              type="text"
              inputMode="numeric"
              value={amountInput}
              onChange={(e) => setAmountInput(formatThousandsInput(e.target.value))}
              placeholder="0"
              className="kf-tabular w-full bg-transparent text-[32px] font-bold leading-tight text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
            />
          </div>

          <div className="mt-3 grid grid-cols-4 gap-2">
            {QUICK_AMOUNT_CHIPS.map((chip) => {
              const selected = parsedAmountIdr === chip.amount;
              return (
                <button
                  key={chip.amount}
                  type="button"
                  onClick={() => setAmountInput(formatThousandsInput(String(chip.amount)))}
                  className={`kf-tabular min-h-[36px] rounded-full border text-[12px] font-semibold transition-colors ${
                    selected
                      ? 'border-[#006BE6] bg-[#006BE6] text-white'
                      : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)] hover:border-[#0A84FF]/50'
                  }`}
                >
                  {chip.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Source Wallet Chips */}
        <div>
          <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
            {txType === 'transfer' ? 'Dompet Asal' : 'Dompet'}
          </p>
          {wallets.length === 0 ? (
            <p className="rounded-xl bg-[var(--kf-bg-inset)] p-3 text-[13px] text-[var(--kf-text-secondary)]">
              Belum ada dompet aktif. Tambahkan dompet di tab Dompet terlebih dahulu.
            </p>
          ) : (
            <div className="flex gap-2 overflow-x-auto pb-1">
              {wallets.map((w) => {
                const selected = walletId === w.id;
                const inst = resolveWalletInstitution(w);
                return (
                  <button
                    key={w.id}
                    type="button"
                    onClick={() => handleSelectSourceWallet(w.id)}
                    className={`flex min-h-[52px] shrink-0 items-center gap-2.5 rounded-2xl border px-3 py-2 text-left transition-colors ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                    }`}
                  >
                    <WalletBrandBadge institution={inst} size="sm" />
                    <div>
                      <p className="text-[13px] font-semibold leading-tight">{w.name}</p>
                      <p className="kf-tabular text-[11px] font-medium text-[var(--kf-text-secondary)]">
                        {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
        </div>

        {/* Destination Wallet Chips (Transfer Only) */}
        {txType === 'transfer' && wallets.length >= 2 && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Dompet Tujuan
            </p>
            <div className="flex gap-2 overflow-x-auto pb-1">
              {wallets
                .filter((w) => w.id !== walletId)
                .map((w) => {
                  const selected = toWalletId === w.id;
                  const inst = resolveWalletInstitution(w);
                  return (
                    <button
                      key={w.id}
                      type="button"
                      onClick={() => setToWalletId(w.id)}
                      className={`flex min-h-[52px] shrink-0 items-center gap-2.5 rounded-2xl border px-3 py-2 text-left transition-colors ${
                        selected
                          ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                          : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                      }`}
                    >
                      <WalletBrandBadge institution={inst} size="sm" />
                      <div>
                        <p className="text-[13px] font-semibold leading-tight">{w.name}</p>
                        <p className="kf-tabular text-[11px] font-medium text-[var(--kf-text-secondary)]">
                          {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                        </p>
                      </div>
                    </button>
                  );
                })}
            </div>
          </div>
        )}

        {/* Category Picker */}
        {txType !== 'transfer' && filteredCategories.length > 0 && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Kategori
            </p>
            <div className="grid grid-cols-2 gap-2">
              {filteredCategories.map((cat) => {
                const selected = categoryId === cat.categoryId;
                const Icon = resolveCategoryIcon(cat.icon, txType);
                return (
                  <button
                    key={cat.categoryId}
                    type="button"
                    onClick={() => setCategoryId(cat.categoryId)}
                    className={`flex min-h-[44px] items-center gap-2 rounded-xl border px-3 py-2 text-left transition-colors ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/10 text-[var(--kf-text-primary)]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)] hover:bg-[var(--kf-bg-inset)]'
                    }`}
                  >
                    <Icon
                      className={`h-4 w-4 shrink-0 ${
                        selected ? 'text-[var(--kf-accent-text)]' : 'text-[var(--kf-text-secondary)]'
                      }`}
                      aria-hidden="true"
                    />
                    <span className="truncate text-[13px] font-semibold">{cat.categoryName}</span>
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Date & Note */}
        <div className="grid grid-cols-1 gap-3">
          <div>
            <label
              htmlFor={dateId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Tanggal
            </label>
            <input
              id={dateId}
              type="date"
              value={dateInput}
              onChange={(e) => setDateInput(e.target.value)}
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>

          <div>
            <label
              htmlFor={noteId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Catatan (Opsional)
            </label>
            <input
              id={noteId}
              type="text"
              value={note}
              maxLength={500}
              onChange={(e) => setNote(e.target.value)}
              placeholder="Tulis keterangan transaksi..."
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
