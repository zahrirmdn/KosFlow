import { useEffect, useId, useRef, useState, type ChangeEvent, type FormEvent } from 'react';
import { ImagePlus, RefreshCw } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatRupiah, formatThousandsInput, parseRupiahInput } from '../../lib/format';
import { compressReceiptImage } from '../../lib/imageCompress';
import { resolveWalletInstitution } from '../../lib/institutions';
import type { MemberBalanceDTO, SimplifiedDebtDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

interface SettlementSheetProps {
  open: boolean;
  groupId: string;
  members: MemberBalanceDTO[];
  myMemberId: string | null;
  prefilledDebt?: SimplifiedDebtDTO | null;
  onClose: () => void;
  onSuccess: (title: string, message: string) => void;
}

export function SettlementSheet({
  open,
  groupId,
  members,
  myMemberId,
  prefilledDebt,
  onClose,
  onSuccess,
}: SettlementSheetProps) {
  const { wallets, refreshAll } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const [fromMemberId, setFromMemberId] = useState('');
  const [toMemberId, setToMemberId] = useState('');
  const [amountInput, setAmountInput] = useState('');
  const [fromWalletId, setFromWalletId] = useState<string>('');
  const [toWalletId, setToWalletId] = useState<string>('');
  const [note, setNote] = useState('');
  const [confirmImmediately, setConfirmImmediately] = useState(true);
  const [ocrAmountIdr, setOcrAmountIdr] = useState<number | null>(null);
  const [isScanningProof, setIsScanningProof] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const fromSelectId = useId();
  const toSelectId = useId();
  const amountId = useId();
  const noteId = useId();

  const activeMembers = members.filter((m) => m.isActive);

  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    setOcrAmountIdr(null);
    setNote('');

    const defaultWalletId = wallets.find((w) => w.isDefault)?.id ?? wallets[0]?.id ?? '';

    if (prefilledDebt) {
      setFromMemberId(prefilledDebt.fromMemberId);
      setToMemberId(prefilledDebt.toMemberId);
      setAmountInput(formatThousandsInput(String(prefilledDebt.amountIdr)));
      setConfirmImmediately(prefilledDebt.toMemberId === myMemberId);
    } else {
      const initialFrom = myMemberId ?? activeMembers[0]?.memberId ?? '';
      const initialTo =
        activeMembers.find((m) => m.memberId !== initialFrom)?.memberId ?? '';
      setFromMemberId(initialFrom);
      setToMemberId(initialTo);
      setAmountInput('');
      setConfirmImmediately(initialTo === myMemberId);
    }

    setFromWalletId(defaultWalletId);
    setToWalletId(defaultWalletId);
  }, [open, prefilledDebt, myMemberId, wallets]);

  const isViewerDebtor = Boolean(myMemberId && fromMemberId === myMemberId);
  const isViewerCreditor = Boolean(myMemberId && toMemberId === myMemberId);

  const handleScanTransferProof = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;

    setIsScanningProof(true);
    setErrorMessage(null);
    try {
      const compressed = await compressReceiptImage(file);
      const parsed = await kosFlowApi.parseReceipt({
        imageBase64: compressed.imageBase64,
        mimeType: compressed.mimeType,
      });
      if (parsed.totalAmountIdr > 0) {
        setOcrAmountIdr(parsed.totalAmountIdr);
        setAmountInput(formatThousandsInput(String(parsed.totalAmountIdr)));
      } else {
        setErrorMessage('Nominal transfer tidak terdeteksi jelas. Silakan ketik nominal manual.');
      }
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError || err instanceof Error
          ? `${err.message} Silakan ketik nominal transfer secara manual.`
          : 'Gagal membaca bukti transfer.'
      );
    } finally {
      setIsScanningProof(false);
    }
  };

  const parsedAmountIdr = parseRupiahInput(amountInput);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (!fromMemberId || !toMemberId || fromMemberId === toMemberId) {
      setErrorMessage('Pilih pengirim dan penerima yang berbeda.');
      return;
    }
    if (parsedAmountIdr <= 0) {
      setErrorMessage('Nominal pelunasan wajib lebih dari Rp0.');
      return;
    }

    setIsSubmitting(true);
    try {
      const settlement = await kosFlowApi.createGroupSettlement(groupId, {
        fromMemberId,
        toMemberId,
        amountIdr: parsedAmountIdr,
        fromWalletId: isViewerDebtor && fromWalletId ? fromWalletId : undefined,
        toWalletId: isViewerCreditor && toWalletId ? toWalletId : undefined,
        note: note.trim() || undefined,
        ocrExtractedAmountIdr: ocrAmountIdr ?? undefined,
      });

      if (isViewerCreditor && confirmImmediately) {
        await kosFlowApi.confirmSettlement(
          settlement.id,
          toWalletId || undefined
        );
        await refreshAll({ silent: true });
        onClose();
        onSuccess(
          'Pelunasan Lunas',
          `Pelunasan ${formatRupiah(parsedAmountIdr)} langsung dikonfirmasi dan saldo diperbarui.`
        );
      } else {
        await refreshAll({ silent: true });
        onClose();
        onSuccess(
          'Pelunasan Diajukan',
          `Pengajuan pelunasan ${formatRupiah(parsedAmountIdr)} menunggu konfirmasi penerima.`
        );
      }
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan pelunasan.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Pelunasan Utang Kos"
      subtitle="Catat transfer pelunasan antar anggota grup."
      footer={
        <button
          type="submit"
          form="settlement-form"
          disabled={isSubmitting}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting
            ? 'Memproses...'
            : isViewerCreditor && confirmImmediately
              ? 'Tandai Lunas Sekarang'
              : 'Ajukan Pelunasan'}
        </button>
      }
    >
      <input
        ref={fileInputRef}
        type="file"
        accept="image/*"
        onChange={(e) => void handleScanTransferProof(e)}
        className="hidden"
      />

      <form id="settlement-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        {/* Optional Transfer Proof Scan */}
        <button
          type="button"
          disabled={isScanningProof}
          onClick={() => fileInputRef.current?.click()}
          className="kf-card flex min-h-[48px] w-full items-center justify-center gap-2 rounded-2xl px-4 text-[13.5px] font-semibold text-[var(--kf-accent-text)] transition-transform active:scale-[0.98] disabled:opacity-60"
        >
          {isScanningProof ? (
            <>
              <RefreshCw className="h-4 w-4 animate-spin" aria-hidden="true" />
              <span>Membaca nominal bukti transfer...</span>
            </>
          ) : (
            <>
              <ImagePlus className="h-4 w-4" aria-hidden="true" />
              <span>Scan Nominal dari Bukti Transfer (Opsional)</span>
            </>
          )}
        </button>

        {/* Payer & Receiver */}
        <div className="grid grid-cols-2 gap-2.5">
          <div>
            <label
              htmlFor={fromSelectId}
              className="mb-1.5 block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Pengirim
            </label>
            <select
              id={fromSelectId}
              value={fromMemberId}
              onChange={(e) => {
                const next = e.target.value;
                setFromMemberId(next);
                if (next === toMemberId) {
                  const other = activeMembers.find((m) => m.memberId !== next);
                  if (other) setToMemberId(other.memberId);
                }
              }}
              className="kf-card h-12 w-full rounded-[14px] px-3 text-[14px] font-semibold text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
            >
              {activeMembers.map((m) => (
                <option key={m.memberId} value={m.memberId}>
                  {m.displayName}
                </option>
              ))}
            </select>
          </div>

          <div>
            <label
              htmlFor={toSelectId}
              className="mb-1.5 block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Penerima
            </label>
            <select
              id={toSelectId}
              value={toMemberId}
              onChange={(e) => {
                const next = e.target.value;
                setToMemberId(next);
                setConfirmImmediately(next === myMemberId);
              }}
              className="kf-card h-12 w-full rounded-[14px] px-3 text-[14px] font-semibold text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
            >
              {activeMembers
                .filter((m) => m.memberId !== fromMemberId)
                .map((m) => (
                  <option key={m.memberId} value={m.memberId}>
                    {m.displayName}
                  </option>
                ))}
            </select>
          </div>
        </div>

        {/* Amount */}
        <div className="kf-card rounded-[22px] p-4">
          <label
            htmlFor={amountId}
            className="block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nominal Pelunasan
          </label>
          <div className="mt-1.5 flex items-baseline gap-1.5">
            <span className="text-[22px] font-bold text-[var(--kf-text-secondary)]">Rp</span>
            <input
              id={amountId}
              type="text"
              inputMode="numeric"
              value={amountInput}
              onChange={(e) => setAmountInput(formatThousandsInput(e.target.value))}
              placeholder="0"
              className="kf-tabular w-full bg-transparent text-[30px] font-bold leading-tight text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
            />
          </div>
        </div>

        {/* Source Wallet (when viewer is debtor) */}
        {isViewerDebtor && wallets.length > 0 && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Dompet Sumber (Opsional)
            </p>
            <div className="flex gap-2 overflow-x-auto pb-1">
              <button
                type="button"
                onClick={() => setFromWalletId('')}
                className={`min-h-[46px] shrink-0 rounded-2xl border px-3 text-[12.5px] font-semibold ${
                  fromWalletId === ''
                    ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                    : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-secondary)]'
                }`}
              >
                Tanpa Dompet
              </button>
              {wallets.map((w) => {
                const selected = fromWalletId === w.id;
                const inst = resolveWalletInstitution(w);
                return (
                  <button
                    key={w.id}
                    type="button"
                    onClick={() => setFromWalletId(w.id)}
                    className={`flex min-h-[46px] shrink-0 items-center gap-2 rounded-2xl border px-3 py-1.5 text-left ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                    }`}
                  >
                    <WalletBrandBadge institution={inst} size="sm" />
                    <div>
                      <p className="text-[12.5px] font-semibold leading-tight">{w.name}</p>
                      <p className="kf-tabular text-[11px] text-[var(--kf-text-secondary)]">
                        {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Destination Wallet & Direct Confirm (when viewer is creditor) */}
        {isViewerCreditor && (
          <div className="space-y-3">
            {wallets.length > 0 && (
              <div>
                <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
                  Masukkan ke Dompet (Opsional)
                </p>
                <div className="flex gap-2 overflow-x-auto pb-1">
                  <button
                    type="button"
                    onClick={() => setToWalletId('')}
                    className={`min-h-[46px] shrink-0 rounded-2xl border px-3 text-[12.5px] font-semibold ${
                      toWalletId === ''
                        ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-secondary)]'
                    }`}
                  >
                    Tanpa Dompet
                  </button>
                  {wallets.map((w) => {
                    const selected = toWalletId === w.id;
                    const inst = resolveWalletInstitution(w);
                    return (
                      <button
                        key={w.id}
                        type="button"
                        onClick={() => setToWalletId(w.id)}
                        className={`flex min-h-[46px] shrink-0 items-center gap-2 rounded-2xl border px-3 py-1.5 text-left ${
                          selected
                            ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                            : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                        }`}
                      >
                        <WalletBrandBadge institution={inst} size="sm" />
                        <p className="text-[12.5px] font-semibold">{w.name}</p>
                      </button>
                    );
                  })}
                </div>
              </div>
            )}

            <div className="kf-card flex items-center justify-between gap-3 rounded-2xl px-4 py-3">
              <div>
                <p className="text-[13.5px] font-semibold text-[var(--kf-text-primary)]">
                  Langsung Konfirmasi Lunas
                </p>
                <p className="text-[11.5px] text-[var(--kf-text-secondary)]">
                  Dana sudah diterima dan langsung memotong utang anggota.
                </p>
              </div>
              <button
                type="button"
                role="switch"
                aria-checked={confirmImmediately}
                aria-label="Langsung konfirmasi lunas"
                onClick={() => setConfirmImmediately((prev) => !prev)}
                className={`relative inline-flex h-7 w-12 shrink-0 items-center rounded-full transition-colors ${
                  confirmImmediately ? 'bg-[#0A84FF]' : 'bg-[var(--kf-bg-pill-track)]'
                }`}
              >
                <span
                  className={`inline-block h-5 w-5 transform rounded-full bg-white shadow transition-transform ${
                    confirmImmediately ? 'translate-x-6' : 'translate-x-1'
                  }`}
                />
              </button>
            </div>
          </div>
        )}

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
            maxLength={300}
            value={note}
            onChange={(e) => setNote(e.target.value)}
            placeholder="Contoh: Transfer BCA"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
