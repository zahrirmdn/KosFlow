import { useEffect, useId, useMemo, useRef, useState, type ChangeEvent, type FormEvent } from 'react';
import { Camera, Check, ImagePlus, PenLine, RefreshCw, Users } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, createIdempotencyKey, kosFlowApi } from '../../lib/api';
import { resolveCategoryIcon } from '../../lib/categories';
import {
  formatRupiah,
  formatThousandsInput,
  getTodayDateInputValue,
  isoFromDateInput,
  parseRupiahInput,
} from '../../lib/format';
import { compressReceiptImage } from '../../lib/imageCompress';
import { resolveWalletInstitution } from '../../lib/institutions';
import type { GroupExpenseScanDraft } from '../groups/GroupExpenseSheet';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

import type { ParsedReceiptItem } from '../../lib/types';

type ScanStage = 'pick' | 'scanning' | 'review';

interface ScanReceiptSheetProps {
  open: boolean;
  onClose: () => void;
  onSwitchToManual: () => void;
  onConvertToGroupSplit?: (draft: GroupExpenseScanDraft) => void;
  onSuccess: (title: string, message: string) => void;
}

export function ScanReceiptSheet({
  open,
  onClose,
  onSwitchToManual,
  onConvertToGroupSplit,
  onSuccess,
}: ScanReceiptSheetProps) {
  const { wallets, categories, createTransaction } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const cameraInputRef = useRef<HTMLInputElement | null>(null);
  const galleryInputRef = useRef<HTMLInputElement | null>(null);

  const [stage, setStage] = useState<ScanStage>('pick');
  const [previewUrl, setPreviewUrl] = useState<string | null>(null);
  const [scanError, setScanError] = useState<string | null>(null);

  // Review form fields (note is STRICTLY initialized empty)
  const [amountInput, setAmountInput] = useState('');
  const [dateInput, setDateInput] = useState(getTodayDateInputValue);
  const [walletId, setWalletId] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [suggestedCategoryId, setSuggestedCategoryId] = useState<string | null>(null);
  const [note, setNote] = useState('');
  const [items, setItems] = useState<ParsedReceiptItem[]>([]);
  const [itemsSubtotalIdr, setItemsSubtotalIdr] = useState(0);
  const [adjustmentIdr, setAdjustmentIdr] = useState(0);
  const [idempotencyKey, setIdempotencyKey] = useState('');
  const [isSaving, setIsSaving] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);

  const amountId = useId();
  const dateId = useId();
  const noteId = useId();

  const expenseCategories = useMemo(
    () => categories.filter((c) => c.type === 'expense'),
    [categories]
  );

  useEffect(() => {
    if (!open) return;
    setStage('pick');
    setPreviewUrl(null);
    setScanError(null);
    setSaveError(null);
    setAmountInput('');
    setDateInput(getTodayDateInputValue());
    setNote('');
    setItems([]);
    setItemsSubtotalIdr(0);
    setAdjustmentIdr(0);
    setSuggestedCategoryId(null);
    setIdempotencyKey(createIdempotencyKey());

    const defaultWallet = wallets.find((w) => w.isDefault) ?? wallets[0];
    setWalletId(defaultWallet?.id ?? '');
    setCategoryId(expenseCategories[0]?.categoryId ?? '');
  }, [open, wallets, expenseCategories]);

  const processSelectedFile = async (file: File) => {
    setStage('scanning');
    setScanError(null);
    setSaveError(null);
    setNote('');

    try {
      const compressed = await compressReceiptImage(file);
      setPreviewUrl(compressed.previewDataUrl);

      const categoryNames = expenseCategories.map((c) => c.categoryName);
      const parsed = await kosFlowApi.parseReceipt({
        imageBase64: compressed.imageBase64,
        mimeType: compressed.mimeType,
        categories: categoryNames.length > 0 ? categoryNames : undefined,
      });

      setAmountInput(
        parsed.totalAmountIdr > 0
          ? formatThousandsInput(String(parsed.totalAmountIdr))
          : ''
      );
      setDateInput(parsed.transactionDate || getTodayDateInputValue());

      if (parsed.suggestedCategoryName) {
        const normalizedTarget = parsed.suggestedCategoryName.trim().toLowerCase();
        const match = expenseCategories.find(
          (c) => c.categoryName.trim().toLowerCase() === normalizedTarget
        );
        if (match) {
          setCategoryId(match.categoryId);
          setSuggestedCategoryId(match.categoryId);
        }
      } else {
        setSuggestedCategoryId(null);
      }

      setItems(parsed.items);
      setItemsSubtotalIdr(parsed.itemsSubtotalIdr);
      setAdjustmentIdr(parsed.adjustmentIdr);
      // STRICT RULE: note MUST remain empty string "" for user input
      setNote('');
      setStage('review');
    } catch (err) {
      const message =
        err instanceof ApiClientError || err instanceof Error
          ? err.message
          : 'Gagal menganalisis struk secara otomatis.';
      setScanError(
        `${message} Anda tetap dapat mengisi nominal dan kategori secara manual di bawah.`
      );
      setItems([]);
      setItemsSubtotalIdr(0);
      setAdjustmentIdr(0);
      setSuggestedCategoryId(null);
      setNote('');
      setStage('review');
    }
  };

  const handleFileChange = (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    void processSelectedFile(file);
  };

  const parsedTotalIdr = parseRupiahInput(amountInput);

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setSaveError(null);

    if (wallets.length === 0) {
      setSaveError('Tambahkan dompet terlebih dahulu sebelum menyimpan pengeluaran.');
      return;
    }
    if (parsedTotalIdr <= 0) {
      setSaveError('Nominal total dibayar wajib lebih dari 0.');
      return;
    }
    if (!walletId) {
      setSaveError('Pilih dompet pembayar terlebih dahulu.');
      return;
    }

    setIsSaving(true);
    try {
      const trimmedNote = note.trim();
      const validItems = items
        .filter((it) => it.name.trim().length > 0 && it.subtotalIdr > 0)
        .map((it) => ({
          name: it.name.trim(),
          quantity: Math.max(1, Math.trunc(it.quantity)),
          unitPriceIdr: Math.max(0, Math.trunc(it.unitPriceIdr)),
          subtotalIdr: Math.max(1, Math.trunc(it.subtotalIdr)),
        }));

      await createTransaction(
        {
          type: 'expense',
          walletId,
          categoryId: categoryId || undefined,
          totalAmountIdr: parsedTotalIdr,
          note: trimmedNote.length > 0 ? trimmedNote : undefined,
          occurredAt: isoFromDateInput(dateInput),
          source: 'app',
          items: validItems.length > 0 ? validItems : undefined,
        },
        idempotencyKey
      );

      onClose();
      onSuccess(
        'Pengeluaran Struk Disimpan',
        `${formatRupiah(parsedTotalIdr)} berhasil dicatat ke dompet Anda.`
      );
    } catch (err) {
      setSaveError(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan pengeluaran.'
      );
    } finally {
      setIsSaving(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={stage === 'review' ? 'Konfirmasi Hasil Scan' : 'Scan Struk Belanja'}
      subtitle={
        stage === 'review'
          ? 'Periksa nominal dan rincian item sebelum menyimpan.'
          : 'Foto atau unggah struk untuk mengisi nominal dan item otomatis.'
      }
      footer={
        stage === 'review' ? (
          <div className="space-y-2">
            <button
              type="submit"
              form="scan-receipt-form"
              disabled={isSaving || wallets.length === 0}
              className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
            >
              {isSaving ? 'Menyimpan...' : 'Simpan Pengeluaran'}
            </button>

            {onConvertToGroupSplit && (
              <button
                type="button"
                disabled={isSaving}
                onClick={() => {
                  const selectedCatName =
                    expenseCategories.find((c) => c.categoryId === categoryId)?.categoryName ??
                    null;
                  onClose();
                  onConvertToGroupSplit({
                    totalAmountIdr: parsedTotalIdr,
                    transactionDate: dateInput || null,
                    suggestedCategoryName: selectedCatName,
                    items,
                    previewUrl,
                  });
                }}
                className="kf-card flex h-[46px] w-full items-center justify-center gap-2 rounded-2xl text-[14px] font-semibold text-[var(--kf-accent-text)] transition-transform active:scale-[0.98]"
              >
                <Users className="h-4 w-4" aria-hidden="true" />
                <span>Jadikan Patungan Kos</span>
              </button>
            )}
          </div>
        ) : undefined
      }
    >
      {/* Hidden File Inputs */}
      <input
        ref={cameraInputRef}
        type="file"
        accept="image/*"
        capture="environment"
        onChange={handleFileChange}
        className="hidden"
      />
      <input
        ref={galleryInputRef}
        type="file"
        accept="image/*"
        onChange={handleFileChange}
        className="hidden"
      />

      {stage === 'pick' && (
        <div className="space-y-3 pt-1">
          <button
            type="button"
            onClick={() => cameraInputRef.current?.click()}
            className="flex h-[56px] w-full items-center justify-center gap-2.5 rounded-2xl bg-[#0A84FF] px-5 text-[18px] font-semibold text-white shadow-[0_10px_22px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98]"
          >
            <Camera className="h-5 w-5" strokeWidth={2.2} aria-hidden="true" />
            <span>Ambil Foto Struk</span>
          </button>

          <button
            type="button"
            onClick={() => galleryInputRef.current?.click()}
            className="kf-card flex h-[52px] w-full items-center justify-center gap-2.5 rounded-2xl px-5 text-[15px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-[0.98]"
          >
            <ImagePlus className="h-4 w-4" strokeWidth={2.2} aria-hidden="true" />
            <span>Pilih dari Galeri</span>
          </button>

          <button
            type="button"
            onClick={() => {
              onClose();
              onSwitchToManual();
            }}
            className="flex min-h-[46px] w-full items-center justify-center gap-2 rounded-2xl text-[14px] font-semibold text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]"
          >
            <PenLine className="h-4 w-4" aria-hidden="true" />
            <span>Input Manual</span>
          </button>
        </div>
      )}

      {stage === 'scanning' && (
        <div className="space-y-4 py-2">
          <div className="kf-card flex flex-col items-center rounded-[24px] p-6 text-center">
            <div className="mb-3 flex h-12 w-12 items-center justify-center rounded-full bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
              <RefreshCw className="h-5 w-5 animate-spin" aria-hidden="true" />
            </div>
            <p className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
              Membaca struk dengan AI
            </p>
            <p className="mt-1 text-[13px] text-[var(--kf-text-secondary)]">
              Mengompres foto dan mengekstrak nominal akhir serta rincian item...
            </p>
          </div>
          <SkeletonCard height={120} label="Memproses hasil baca struk" />
        </div>
      )}

      {stage === 'review' && (
        <form id="scan-receipt-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
          {scanError && <ErrorBanner message={scanError} />}

          {/* Thumbnail + Re-capture Buttons */}
          {previewUrl && (
            <div className="kf-card flex items-center gap-3 rounded-2xl p-3">
              <img
                src={previewUrl}
                alt="Pratinjau struk belanja"
                width={64}
                height={64}
                className="h-16 w-16 shrink-0 rounded-xl border border-[var(--kf-border-subtle)] object-cover"
              />
              <div className="min-w-0 flex-1">
                <p className="text-[13px] font-semibold text-[var(--kf-text-primary)]">
                  Foto Struk Terlampir
                </p>
                <div className="mt-2 flex gap-2">
                  <button
                    type="button"
                    onClick={() => cameraInputRef.current?.click()}
                    className="kf-inset flex min-h-[36px] items-center gap-1.5 rounded-xl px-3 text-[12px] font-semibold text-[var(--kf-text-primary)]"
                  >
                    <Camera className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>Foto Ulang</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => galleryInputRef.current?.click()}
                    className="kf-inset flex min-h-[36px] items-center gap-1.5 rounded-xl px-3 text-[12px] font-semibold text-[var(--kf-text-primary)]"
                  >
                    <ImagePlus className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>Galeri</span>
                  </button>
                </div>
              </div>
            </div>
          )}

          {/* Nominal Akhir Dibayar */}
          <div className="kf-card rounded-[22px] p-4">
            <label
              htmlFor={amountId}
              className="block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Nominal Akhir Dibayar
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
                className="kf-tabular w-full bg-transparent text-[30px] font-bold leading-tight text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>
          </div>

          {/* Wallet Selector */}
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Dompet Pembayar
            </p>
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
                      <p className="kf-tabular text-[11px] font-medium text-[var(--kf-text-secondary)]">
                        {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>

          {/* Suggested Category */}
          {expenseCategories.length > 0 && (
            <div>
              <div className="mb-2 flex items-center justify-between gap-2">
                <p className="text-[13px] font-semibold text-[var(--kf-text-secondary)]">
                  Kategori
                </p>
                {suggestedCategoryId && suggestedCategoryId === categoryId && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#0A84FF]/12 px-2.5 py-0.5 text-[11px] font-semibold text-[var(--kf-accent-text)]">
                    <Check className="h-3 w-3" aria-hidden="true" />
                    <span>Saran Otomatis</span>
                  </span>
                )}
              </div>
              <div className="grid grid-cols-2 gap-2">
                {expenseCategories.map((cat) => {
                  const selected = categoryId === cat.categoryId;
                  const Icon = resolveCategoryIcon(cat.icon, 'expense');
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

          {/* Date & Empty Note */}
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
              placeholder="Isi catatan sendiri jika perlu..."
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>

          {/* Original Receipt Items + Separate Summary Block */}
          {items.length > 0 && (
            <div className="kf-card space-y-3 rounded-[22px] p-4">
              <div className="flex items-center justify-between gap-2">
                <h3 className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                  Rincian Barang ({items.length})
                </h3>
                <span className="text-[11.5px] text-[var(--kf-text-secondary)]">
                  Harga asli sesuai struk
                </span>
              </div>

              <ul className="space-y-2">
                {items.map((item, index) => (
                  <li
                    key={`${item.name}-${index}`}
                    className="flex items-start justify-between gap-3 text-[13.5px]"
                  >
                    <div className="min-w-0 flex-1">
                      <p className="font-medium text-[var(--kf-text-primary)]">{item.name}</p>
                      <p className="kf-tabular text-[12px] text-[var(--kf-text-secondary)]">
                        {item.quantity}x {formatRupiah(item.unitPriceIdr)}
                      </p>
                    </div>
                    <span className="kf-tabular shrink-0 font-semibold text-[var(--kf-text-primary)]">
                      {formatRupiah(item.subtotalIdr)}
                    </span>
                  </li>
                ))}
              </ul>

              <div className="space-y-1.5 rounded-2xl bg-[var(--kf-bg-inset)] p-3 text-[13px]">
                <div className="flex justify-between text-[var(--kf-text-secondary)]">
                  <span>Subtotal Barang</span>
                  <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                    {formatRupiah(itemsSubtotalIdr)}
                  </span>
                </div>

                {adjustmentIdr !== 0 && (
                  <div className="flex justify-between text-[var(--kf-text-secondary)]">
                    <span>
                      {adjustmentIdr < 0 ? 'Diskon / Potongan' : 'Diskon / Biaya Tambahan'}
                    </span>
                    <span
                      className={`kf-tabular font-semibold ${
                        adjustmentIdr < 0
                          ? 'text-[var(--kf-success-text)]'
                          : 'text-[var(--kf-text-primary)]'
                      }`}
                    >
                      {adjustmentIdr < 0
                        ? `-${formatRupiah(Math.abs(adjustmentIdr))}`
                        : `+${formatRupiah(adjustmentIdr)}`}
                    </span>
                  </div>
                )}

                <div className="flex justify-between border-t border-[var(--kf-border-subtle)] pt-1.5 text-[14px] font-bold text-[var(--kf-text-primary)]">
                  <span>Total Dibayar</span>
                  <span className="kf-tabular">{formatRupiah(parsedTotalIdr)}</span>
                </div>
              </div>
            </div>
          )}

          {saveError && <ErrorBanner message={saveError} />}
        </form>
      )}
    </BottomSheet>
  );
}
