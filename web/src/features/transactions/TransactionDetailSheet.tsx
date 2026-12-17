import { useEffect, useState } from 'react';
import { Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { transactionTypeLabel } from '../../lib/categories';
import { formatRupiah, formatShortDateId, formatTimeId } from '../../lib/format';
import type { TransactionDTO, TransactionDetailResponse } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';

interface TransactionDetailSheetProps {
  open: boolean;
  transaction: TransactionDTO | null;
  onClose: () => void;
  onDeleted: (title: string, message: string) => void;
}

export function TransactionDetailSheet({
  open,
  transaction,
  onClose,
  onDeleted,
}: TransactionDetailSheetProps) {
  const { walletById, categoryById, deleteTransaction } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [detail, setDetail] = useState<TransactionDetailResponse | null>(null);
  const [isLoadingDetail, setIsLoadingDetail] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [isDeleting, setIsDeleting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  useEffect(() => {
    if (!open || !transaction) {
      setDetail(null);
      setConfirmDelete(false);
      setErrorMessage(null);
      return;
    }

    let cancelled = false;
    setIsLoadingDetail(true);
    kosFlowApi
      .getTransactionDetail(transaction.id)
      .then((res) => {
        if (!cancelled) {
          setDetail(res);
        }
      })
      .catch(() => {
        // Fallback silently to summary transaction fields if offline
      })
      .finally(() => {
        if (!cancelled) {
          setIsLoadingDetail(false);
        }
      });

    return () => {
      cancelled = true;
    };
  }, [open, transaction]);

  if (!transaction) return null;

  const tx = detail?.transaction ?? transaction;
  const walletName =
    detail?.wallet?.name ?? walletById.get(tx.walletId)?.name ?? 'Dompet';
  const toWalletName = tx.toWalletId ? walletById.get(tx.toWalletId)?.name : null;
  const categoryName =
    detail?.category?.name ??
    (tx.categoryId ? categoryById.get(tx.categoryId)?.categoryName : null);

  const canDelete = detail?.canDelete ?? true;

  const itemsSubtotal = (detail?.items ?? []).reduce((acc, item) => acc + item.subtotalIdr, 0);
  const adjustmentIdr =
    detail && detail.items.length > 0 ? tx.totalAmountIdr - itemsSubtotal : 0;

  const handleConfirmDelete = async () => {
    setErrorMessage(null);
    setIsDeleting(true);
    try {
      const res = await deleteTransaction(tx.id);
      onClose();
      onDeleted(
        'Transaksi Dihapus',
        res.message || 'Transaksi berhasil dihapus dan saldo dompet telah dikembalikan.'
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus transaksi.'
      );
    } finally {
      setIsDeleting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Detail Transaksi"
      subtitle={`${transactionTypeLabel(tx.type)} • ${formatShortDateId(tx.occurredAt)}, ${formatTimeId(tx.occurredAt)}`}
    >
      <div className="space-y-4">
        {/* Hero Amount */}
        <div className="kf-card rounded-[24px] p-5 text-center">
          <span className="inline-block rounded-full bg-[var(--kf-bg-inset)] px-3 py-1 text-[12px] font-semibold text-[var(--kf-text-secondary)]">
            {categoryName ?? transactionTypeLabel(tx.type)}
          </span>
          <p className="kf-tabular mt-3 text-[30px] font-bold leading-tight text-[var(--kf-text-primary)]">
            {formatRupiah(tx.totalAmountIdr, { hidden: isBalanceHidden })}
          </p>
          {tx.note && (
            <p className="mt-2 text-[14px] text-[var(--kf-text-secondary)]">{tx.note}</p>
          )}
        </div>

        {/* Metadata Rows */}
        <div className="kf-card divide-y divide-[var(--kf-border-subtle)] rounded-[22px]">
          <div className="flex items-center justify-between gap-3 px-4 py-3 text-[14px]">
            <span className="text-[var(--kf-text-secondary)]">
              {tx.type === 'transfer' ? 'Dompet Asal' : 'Dompet'}
            </span>
            <span className="font-semibold text-[var(--kf-text-primary)]">{walletName}</span>
          </div>

          {tx.type === 'transfer' && toWalletName && (
            <div className="flex items-center justify-between gap-3 px-4 py-3 text-[14px]">
              <span className="text-[var(--kf-text-secondary)]">Dompet Tujuan</span>
              <span className="font-semibold text-[var(--kf-text-primary)]">{toWalletName}</span>
            </div>
          )}

          {categoryName && (
            <div className="flex items-center justify-between gap-3 px-4 py-3 text-[14px]">
              <span className="text-[var(--kf-text-secondary)]">Kategori</span>
              <span className="font-semibold text-[var(--kf-text-primary)]">{categoryName}</span>
            </div>
          )}

          <div className="flex items-center justify-between gap-3 px-4 py-3 text-[14px]">
            <span className="text-[var(--kf-text-secondary)]">Tanggal &amp; Jam</span>
            <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
              {formatShortDateId(tx.occurredAt)}, {formatTimeId(tx.occurredAt)}
            </span>
          </div>
        </div>

        {/* Receipt Items Breakdown */}
        {isLoadingDetail && !detail ? (
          <SkeletonCard height={100} label="Memuat rincian transaksi" />
        ) : (
          detail &&
          detail.items.length > 0 && (
            <div className="kf-card space-y-3 rounded-[22px] p-4">
              <h3 className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                Rincian Item Struk ({detail.items.length})
              </h3>
              <ul className="space-y-2">
                {detail.items.map((item) => (
                  <li key={item.id} className="flex items-start justify-between gap-3 text-[13.5px]">
                    <div className="min-w-0 flex-1">
                      <p className="font-medium text-[var(--kf-text-primary)]">{item.name}</p>
                      <p className="kf-tabular text-[12px] text-[var(--kf-text-secondary)]">
                        {item.quantity}x {formatRupiah(item.unitPriceIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>
                    <span className="kf-tabular shrink-0 font-semibold text-[var(--kf-text-primary)]">
                      {formatRupiah(item.subtotalIdr, { hidden: isBalanceHidden })}
                    </span>
                  </li>
                ))}
              </ul>

              <div className="space-y-1.5 border-t border-[var(--kf-border-subtle)] pt-3 text-[13px]">
                <div className="flex justify-between text-[var(--kf-text-secondary)]">
                  <span>Subtotal Barang</span>
                  <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                    {formatRupiah(itemsSubtotal, { hidden: isBalanceHidden })}
                  </span>
                </div>
                {adjustmentIdr !== 0 && (
                  <div className="flex justify-between text-[var(--kf-text-secondary)]">
                    <span>
                      {adjustmentIdr < 0 ? 'Diskon / Voucher' : 'Biaya Tambahan / Ongkir'}
                    </span>
                    <span
                      className={`kf-tabular font-semibold ${
                        adjustmentIdr < 0
                          ? 'text-[var(--kf-success-text)]'
                          : 'text-[var(--kf-text-primary)]'
                      }`}
                    >
                      {isBalanceHidden
                        ? 'Rp ••••••'
                        : adjustmentIdr < 0
                          ? `-${formatRupiah(Math.abs(adjustmentIdr))}`
                          : `+${formatRupiah(adjustmentIdr)}`}
                    </span>
                  </div>
                )}
                <div className="flex justify-between pt-1 text-[14px] font-bold text-[var(--kf-text-primary)]">
                  <span>Total Dibayar</span>
                  <span className="kf-tabular">
                    {formatRupiah(tx.totalAmountIdr, { hidden: isBalanceHidden })}
                  </span>
                </div>
              </div>
            </div>
          )
        )}

        {errorMessage && <ErrorBanner message={errorMessage} />}

        {/* Delete Action */}
        {canDelete ? (
          !confirmDelete ? (
            <button
              type="button"
              onClick={() => setConfirmDelete(true)}
              className="flex h-[50px] w-full items-center justify-center gap-2 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] text-[15px] font-semibold text-[var(--kf-danger-text)] transition-transform active:scale-[0.98]"
            >
              <Trash2 className="h-4 w-4" aria-hidden="true" />
              <span>Hapus Transaksi</span>
            </button>
          ) : (
            <div className="rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-4">
              <p className="text-[13.5px] font-medium text-[var(--kf-text-primary)]">
                Yakin ingin menghapus transaksi ini? Saldo dompet akan dikembalikan otomatis.
              </p>
              <div className="mt-3 flex gap-2">
                <button
                  type="button"
                  disabled={isDeleting}
                  onClick={() => void handleConfirmDelete()}
                  className="flex min-h-[44px] flex-1 items-center justify-center rounded-xl bg-[#DC2626] px-3 text-[14px] font-semibold text-white disabled:opacity-60"
                >
                  {isDeleting ? 'Menghapus...' : 'Ya, Hapus'}
                </button>
                <button
                  type="button"
                  disabled={isDeleting}
                  onClick={() => setConfirmDelete(false)}
                  className="kf-card flex min-h-[44px] flex-1 items-center justify-center rounded-xl px-3 text-[14px] font-semibold text-[var(--kf-text-primary)]"
                >
                  Batal
                </button>
              </div>
            </div>
          )
        ) : (
          <p className="rounded-2xl bg-[var(--kf-bg-inset)] p-3.5 text-center text-[12.5px] text-[var(--kf-text-secondary)]">
            Transaksi patungan yang sudah memiliki pelunasan tidak dapat dihapus.
          </p>
        )}
      </div>
    </BottomSheet>
  );
}
