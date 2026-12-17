import { useEffect, useState } from 'react';
import { Pencil, Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatRupiah, formatShortDateId, formatTimeId } from '../../lib/format';
import type { TransactionDTO, TransactionDetailResponse } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';

interface GroupSplitDetailSheetProps {
  open: boolean;
  transaction: TransactionDTO | null;
  onClose: () => void;
  onEditSplit: (detail: TransactionDetailResponse) => void;
  onDeleted: (title: string, message: string) => void;
}

export function GroupSplitDetailSheet({
  open,
  transaction,
  onClose,
  onEditSplit,
  onDeleted,
}: GroupSplitDetailSheetProps) {
  const { deleteTransaction } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [detail, setDetail] = useState<TransactionDetailResponse | null>(null);
  const [isLoading, setIsLoading] = useState(false);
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
    setIsLoading(true);
    setErrorMessage(null);

    kosFlowApi
      .getTransactionDetail(transaction.id)
      .then((res) => {
        if (!cancelled) {
          setDetail(res);
        }
      })
      .catch((err) => {
        if (!cancelled) {
          setErrorMessage(
            err instanceof ApiClientError ? err.message : 'Gagal memuat detail patungan.'
          );
        }
      })
      .finally(() => {
        if (!cancelled) {
          setIsLoading(false);
        }
      });

    return () => {
      cancelled = true;
    };
  }, [open, transaction]);

  if (!transaction) return null;

  const tx = detail?.transaction ?? transaction;
  const items = detail?.items ?? [];
  const splits = detail?.splits ?? [];
  const itemsSubtotalIdr = items.reduce((acc, item) => acc + item.subtotalIdr, 0);
  const adjustmentIdr = items.length > 0 ? tx.totalAmountIdr - itemsSubtotalIdr : 0;

  const canEdit = detail?.canEdit ?? false;
  const canDelete = detail?.canDelete ?? false;

  const handleDelete = async () => {
    setErrorMessage(null);
    setIsDeleting(true);
    try {
      const res = await deleteTransaction(tx.id);
      onClose();
      onDeleted(
        'Patungan Dihapus',
        res.message || 'Catatan patungan berhasil dihapus dan saldo dompet telah dikembalikan.'
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus catatan patungan.'
      );
    } finally {
      setIsDeleting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Detail Patungan"
      subtitle={`${formatShortDateId(tx.occurredAt)}, ${formatTimeId(tx.occurredAt)}`}
    >
      <div className="space-y-4">
        {errorMessage && <ErrorBanner message={errorMessage} />}

        {/* Hero Summary */}
        <div className="kf-card rounded-[24px] p-5 text-center">
          <span className="inline-block rounded-full bg-[var(--kf-bg-inset)] px-3 py-1 text-[12px] font-semibold text-[var(--kf-text-secondary)]">
            {detail?.category?.name ?? 'Patungan Kos'}
          </span>
          <p className="kf-tabular mt-2.5 text-[30px] font-bold leading-tight text-[var(--kf-text-primary)]">
            {formatRupiah(tx.totalAmountIdr, { hidden: isBalanceHidden })}
          </p>
          {tx.note && (
            <p className="mt-1.5 text-[14px] text-[var(--kf-text-secondary)]">{tx.note}</p>
          )}

          <div className="mt-4 grid grid-cols-2 gap-2.5 text-left">
            <div className="kf-inset rounded-2xl p-3">
              <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">Pentalang</p>
              <p className="mt-0.5 truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                {detail?.payer.displayName ?? 'Anggota'}
              </p>
            </div>
            <div className="kf-inset rounded-2xl p-3">
              <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">
                Porsi Pentalang
              </p>
              <p className="kf-tabular mt-0.5 text-[14px] font-semibold text-[var(--kf-text-primary)]">
                {formatRupiah(tx.personalShareIdr, { hidden: isBalanceHidden })}
              </p>
            </div>
          </div>
        </div>

        {isLoading && !detail ? (
          <SkeletonCard height={140} label="Memuat rincian barang dan pembagian" />
        ) : (
          <>
            {/* Items */}
            {items.length > 0 && (
              <div className="kf-card space-y-3 rounded-[22px] p-4">
                <div className="flex items-center justify-between gap-2">
                  <h3 className="text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
                    Rincian Barang ({items.length})
                  </h3>
                  <span className="text-[11.5px] text-[var(--kf-text-secondary)]">
                    Harga asli struk
                  </span>
                </div>

                <ul className="space-y-2.5">
                  {items.map((item) => (
                    <li
                      key={item.id}
                      className="flex items-start justify-between gap-3 text-[13.5px]"
                    >
                      <div className="min-w-0 flex-1">
                        <p className="font-medium text-[var(--kf-text-primary)]">{item.name}</p>
                        <div className="mt-1 flex flex-wrap items-center gap-1.5">
                          <span className="kf-tabular text-[12px] text-[var(--kf-text-secondary)]">
                            {item.quantity}x {formatRupiah(item.unitPriceIdr, { hidden: isBalanceHidden })}
                          </span>
                          <span
                            className={`rounded-full px-2 py-0.5 text-[10.5px] font-semibold ${
                              item.assignedMemberId
                                ? 'bg-[#0A84FF]/12 text-[var(--kf-accent-text)]'
                                : 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]'
                            }`}
                          >
                            {item.assignedMemberId
                              ? `Khusus: ${item.assignedMemberName ?? 'Anggota'}`
                              : 'Patungan'}
                          </span>
                        </div>
                      </div>
                      <span className="kf-tabular shrink-0 font-semibold text-[var(--kf-text-primary)]">
                        {formatRupiah(item.subtotalIdr, { hidden: isBalanceHidden })}
                      </span>
                    </li>
                  ))}
                </ul>

                <div className="space-y-1.5 rounded-2xl bg-[var(--kf-bg-inset)] p-3 text-[13px]">
                  <div className="flex justify-between text-[var(--kf-text-secondary)]">
                    <span>Subtotal Barang</span>
                    <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                      {formatRupiah(itemsSubtotalIdr, { hidden: isBalanceHidden })}
                    </span>
                  </div>
                  {adjustmentIdr !== 0 && (
                    <div className="flex justify-between text-[var(--kf-text-secondary)]">
                      <span>
                        {adjustmentIdr < 0 ? 'Diskon / Potongan' : 'Biaya Tambahan / Ongkir'}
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
                  <div className="flex justify-between border-t border-[var(--kf-border-subtle)] pt-1.5 text-[14px] font-bold text-[var(--kf-text-primary)]">
                    <span>Total Dibayar</span>
                    <span className="kf-tabular">
                      {formatRupiah(tx.totalAmountIdr, { hidden: isBalanceHidden })}
                    </span>
                  </div>
                </div>
              </div>
            )}

            {/* Split Breakdown */}
            {splits.length > 0 && (
              <div className="kf-card space-y-2.5 rounded-[22px] p-4">
                <h3 className="text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
                  Pembagian Porsi ({splits.length} peserta)
                </h3>
                <ul className="divide-y divide-[var(--kf-border-subtle)]">
                  {splits.map((split) => {
                    const isSelfPayer = split.debtorMemberId === split.creditorMemberId;
                    const statusLabel = isSelfPayer
                      ? 'Sudah ditalangi'
                      : split.status === 'settled'
                        ? 'Lunas'
                        : split.status === 'partial'
                          ? `Sebagian (${formatRupiah(split.paidAmountIdr, { hidden: isBalanceHidden })})`
                          : 'Belum dibayar';

                    const statusClass = isSelfPayer
                      ? 'text-[var(--kf-text-secondary)]'
                      : split.status === 'settled'
                        ? 'text-[var(--kf-accent-text)]'
                        : split.status === 'partial'
                          ? 'text-[var(--kf-warning-text)]'
                          : 'text-[var(--kf-danger-text)]';

                    return (
                      <li
                        key={split.id}
                        className="flex items-center justify-between gap-3 py-2.5 first:pt-1 last:pb-1"
                      >
                        <div className="min-w-0">
                          <p className="truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                            {split.debtorName}
                          </p>
                          <p className={`text-[12px] font-medium ${statusClass}`}>
                            {statusLabel}
                          </p>
                        </div>
                        <span className="kf-tabular shrink-0 text-[14px] font-bold text-[var(--kf-text-primary)]">
                          {formatRupiah(split.owedAmountIdr, { hidden: isBalanceHidden })}
                        </span>
                      </li>
                    );
                  })}
                </ul>
              </div>
            )}

            {/* Edit & Delete Actions */}
            {detail && (canEdit || canDelete) ? (
              <div className="space-y-2.5 pt-1">
                <div className="flex gap-2.5">
                  {canEdit && (
                    <button
                      type="button"
                      onClick={() => {
                        onClose();
                        onEditSplit(detail);
                      }}
                      className="kf-card flex h-[50px] flex-1 items-center justify-center gap-2 rounded-2xl text-[14.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-[0.98]"
                    >
                      <Pencil className="h-4 w-4" aria-hidden="true" />
                      <span>Edit Patungan</span>
                    </button>
                  )}

                  {canDelete && (
                    <button
                      type="button"
                      onClick={() => setConfirmDelete((prev) => !prev)}
                      className="flex h-[50px] flex-1 items-center justify-center gap-2 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] text-[14.5px] font-semibold text-[var(--kf-danger-text)] transition-transform active:scale-[0.98]"
                    >
                      <Trash2 className="h-4 w-4" aria-hidden="true" />
                      <span>Hapus</span>
                    </button>
                  )}
                </div>

                {confirmDelete && (
                  <div className="rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-4">
                    <p className="text-[13.5px] font-medium text-[var(--kf-text-primary)]">
                      Yakin ingin menghapus catatan patungan ini? Saldo dompet pentalang dan porsi hutang grup akan dikembalikan otomatis.
                    </p>
                    <div className="mt-3 flex gap-2">
                      <button
                        type="button"
                        disabled={isDeleting}
                        onClick={() => void handleDelete()}
                        className="flex min-h-[44px] flex-1 items-center justify-center rounded-xl bg-[#DC2626] px-3 text-[14px] font-semibold text-white disabled:opacity-60"
                      >
                        {isDeleting ? 'Menghapus...' : 'Ya, Hapus Patungan'}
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
                )}
              </div>
            ) : (
              detail && (
                <p className="rounded-2xl bg-[var(--kf-bg-inset)] p-3.5 text-center text-[12.5px] text-[var(--kf-text-secondary)]">
                  Patungan yang sudah memiliki pelunasan atau dibuat anggota lain (non-Admin) tidak dapat diubah atau dihapus.
                </p>
              )
            )}
          </>
        )}
      </div>
    </BottomSheet>
  );
}
