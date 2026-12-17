import { useEffect, useId, useState, type FormEvent } from 'react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import {
  formatPeriodMonthLabel,
  formatRupiah,
  formatThousandsInput,
  parseRupiahInput,
} from '../../lib/format';
import { resolveWalletInstitution } from '../../lib/institutions';
import type { RecurringBillDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

interface PayBillSheetProps {
  open: boolean;
  bill: RecurringBillDTO | null;
  month: string;
  onClose: () => void;
  onPaid: (title: string, message: string) => void;
}

export function PayBillSheet({
  open,
  bill,
  month,
  onClose,
  onPaid,
}: PayBillSheetProps) {
  const { wallets, refreshAll } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [walletId, setWalletId] = useState('');
  const [amountInput, setAmountInput] = useState('');
  const [note, setNote] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const amountId = useId();
  const noteId = useId();

  useEffect(() => {
    if (!open || !bill) return;
    setErrorMessage(null);
    setAmountInput(formatThousandsInput(String(bill.amountIdr)));
    setNote('');

    const preferredWallet =
      (bill.walletId && wallets.find((w) => w.id === bill.walletId)) ||
      wallets.find((w) => w.isDefault) ||
      wallets[0];
    setWalletId(preferredWallet?.id ?? '');
  }, [open, bill, wallets]);

  if (!bill) return null;

  const parsedAmountIdr = parseRupiahInput(amountInput);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (!walletId) {
      setErrorMessage('Pilih dompet pembayar terlebih dahulu.');
      return;
    }
    if (parsedAmountIdr <= 0) {
      setErrorMessage('Nominal pembayaran wajib lebih dari Rp0.');
      return;
    }

    setIsSubmitting(true);
    try {
      await kosFlowApi.payBill(bill.id, {
        monthKey: month,
        walletId,
        amountIdr: parsedAmountIdr,
        note: note.trim() || undefined,
      });
      await refreshAll({ silent: true });
      onClose();
      onPaid(
        'Tagihan Dibayar',
        `${bill.title} (${formatRupiah(parsedAmountIdr)}) lunas untuk periode ${formatPeriodMonthLabel(month)}.`
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memproses pembayaran tagihan.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={`Bayar ${bill.title}`}
      subtitle={`Periode ${formatPeriodMonthLabel(month)} • Jatuh tempo tgl ${bill.dueDay}`}
      footer={
        <button
          type="submit"
          form="pay-bill-form"
          disabled={isSubmitting || wallets.length === 0}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting ? 'Memproses...' : 'Konfirmasi Bayar'}
        </button>
      }
    >
      <form id="pay-bill-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        <div className="kf-card rounded-[22px] p-4">
          <label
            htmlFor={amountId}
            className="block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nominal Pembayaran
          </label>
          <div className="mt-1.5 flex items-baseline gap-1.5">
            <span className="text-[22px] font-bold text-[var(--kf-text-secondary)]">Rp</span>
            <input
              id={amountId}
              type="text"
              inputMode="numeric"
              value={amountInput}
              onChange={(e) => setAmountInput(formatThousandsInput(e.target.value))}
              className="kf-tabular w-full bg-transparent text-[28px] font-bold leading-tight text-[var(--kf-text-primary)] focus:outline-none"
            />
          </div>
        </div>

        <div>
          <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
            Dompet Pembayar
          </p>
          {wallets.length === 0 ? (
            <p className="rounded-xl bg-[var(--kf-bg-inset)] p-3 text-[13px] text-[var(--kf-text-secondary)]">
              Tambahkan dompet aktif di tab Dompet terlebih dahulu.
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
                    onClick={() => setWalletId(w.id)}
                    className={`flex min-h-[50px] shrink-0 items-center gap-2.5 rounded-2xl border px-3 py-2 text-left transition-colors ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                    }`}
                  >
                    <WalletBrandBadge institution={inst} size="sm" />
                    <div>
                      <p className="text-[13px] font-semibold leading-tight">{w.name}</p>
                      <p className="kf-tabular text-[11px] text-[var(--kf-text-secondary)]">
                        {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>
                  </button>
                );
              })}
            </div>
          )}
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
            maxLength={500}
            value={note}
            onChange={(e) => setNote(e.target.value)}
            placeholder={`Pembayaran ${bill.title}`}
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[16px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
