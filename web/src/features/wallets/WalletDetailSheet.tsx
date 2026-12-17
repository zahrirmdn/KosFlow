import { useEffect, useState } from 'react';
import { Archive, CheckCircle2, Pencil, Receipt } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatCardNumberMask, formatRupiah } from '../../lib/format';
import { resolveWalletInstitution, walletTypeLabel } from '../../lib/institutions';
import type { TransactionDTO, WalletDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { TransactionListSection } from '../transactions/TransactionListSection';
import { WalletBrandBadge } from './WalletBrandBadge';

interface WalletDetailSheetProps {
  open: boolean;
  wallet: WalletDTO | null;
  onClose: () => void;
  onEditWallet: (wallet: WalletDTO) => void;
  onSelectTransaction: (tx: TransactionDTO) => void;
  onActionFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

export function WalletDetailSheet({
  open,
  wallet,
  onClose,
  onEditWallet,
  onSelectTransaction,
  onActionFeedback,
}: WalletDetailSheetProps) {
  const { transactions, walletById, categoryById, updateWallet } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const [walletTransactions, setWalletTransactions] = useState<TransactionDTO[]>([]);
  const [isLoadingTx, setIsLoadingTx] = useState(false);
  const [confirmArchive, setConfirmArchive] = useState(false);
  const [isMutating, setIsMutating] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  useEffect(() => {
    if (!open || !wallet) {
      setConfirmArchive(false);
      setErrorMessage(null);
      return;
    }

    // Immediate local filter first, then hydrate from backend
    const localFiltered = transactions.filter(
      (t) => t.walletId === wallet.id || t.toWalletId === wallet.id
    );
    setWalletTransactions(localFiltered);
    setIsLoadingTx(true);

    let cancelled = false;
    kosFlowApi
      .getTransactions({ walletId: wallet.id, limit: 40 })
      .then((fetched) => {
        if (!cancelled) {
          setWalletTransactions(fetched);
        }
      })
      .catch(() => {
        // Keep local filtered transactions silently if offline
      })
      .finally(() => {
        if (!cancelled) {
          setIsLoadingTx(false);
        }
      });

    return () => {
      cancelled = true;
    };
  }, [open, wallet, transactions]);

  if (!wallet) return null;

  const institution = resolveWalletInstitution(wallet);
  const cardMask = formatCardNumberMask(wallet.cardNumber, {
    hidden: isBalanceHidden,
    fullWhenVisible: true,
  });

  const handleSetDefault = async () => {
    setErrorMessage(null);
    setIsMutating(true);
    try {
      await updateWallet(wallet.id, { isDefault: true });
      onActionFeedback(
        'success',
        'Dompet Default Diubah',
        `${wallet.name} kini menjadi dompet default Anda.`
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal mengubah dompet default.'
      );
    } finally {
      setIsMutating(false);
    }
  };

  const handleArchive = async () => {
    setErrorMessage(null);
    setIsMutating(true);
    try {
      await updateWallet(wallet.id, { isArchived: true });
      onClose();
      onActionFeedback(
        'success',
        'Dompet Diarsipkan',
        `${wallet.name} dipindahkan ke arsip. Riwayat transaksinya tetap aman.`
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal mengarsipkan dompet.'
      );
    } finally {
      setIsMutating(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={wallet.name}
      subtitle={`${institution.displayName} (${walletTypeLabel(wallet.type)})`}
    >
      <div className="space-y-4">
        {/* Card Preview */}
        <div
          className="rounded-[22px] p-4"
          style={{
            background: `linear-gradient(135deg, ${institution.gradientStart} 0%, ${institution.gradientEnd} 100%)`,
            border: institution.isLightSurface
              ? '1px solid rgba(17,19,24,0.08)'
              : '1px solid rgba(255,255,255,0.2)',
            color: institution.isLightSurface ? '#111318' : '#FFFFFF',
          }}
        >
          <div className="flex items-center justify-between gap-2">
            <WalletBrandBadge institution={institution} onCardSurface />
            {wallet.isDefault && (
              <span className="rounded-full bg-[#0A84FF] px-2.5 py-0.5 text-[11px] font-semibold text-white">
                Default
              </span>
            )}
          </div>

          <p className="mt-4 text-[12px] font-medium opacity-75">Saldo Saat Ini</p>
          <p className="kf-tabular mt-0.5 text-[26px] font-bold leading-tight">
            {formatRupiah(wallet.balanceIdr, { hidden: isBalanceHidden })}
          </p>

          {cardMask && (
            <p className="kf-tabular mt-2 font-mono text-[12.5px] font-semibold opacity-85">
              {cardMask}
            </p>
          )}
        </div>

        {/* Actions */}
        <div className="flex flex-wrap gap-2">
          {!wallet.isDefault && !wallet.isArchived && (
            <button
              type="button"
              disabled={isMutating}
              onClick={() => void handleSetDefault()}
              className="kf-card flex min-h-[44px] flex-1 items-center justify-center gap-1.5 rounded-xl px-3 text-[13.5px] font-semibold text-[var(--kf-accent-text)] transition-transform active:scale-95 disabled:opacity-60"
            >
              <CheckCircle2 className="h-4 w-4" aria-hidden="true" />
              <span>Jadikan Default</span>
            </button>
          )}

          <button
            type="button"
            disabled={isMutating}
            onClick={() => {
              onClose();
              onEditWallet(wallet);
            }}
            className="kf-card flex min-h-[44px] flex-1 items-center justify-center gap-1.5 rounded-xl px-3 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95 disabled:opacity-60"
          >
            <Pencil className="h-4 w-4" aria-hidden="true" />
            <span>Edit</span>
          </button>

          {!wallet.isArchived && (
            <button
              type="button"
              disabled={isMutating}
              onClick={() => setConfirmArchive((prev) => !prev)}
              className="flex min-h-[44px] flex-1 items-center justify-center gap-1.5 rounded-xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] px-3 text-[13.5px] font-semibold text-[var(--kf-danger-text)] transition-transform active:scale-95 disabled:opacity-60"
            >
              <Archive className="h-4 w-4" aria-hidden="true" />
              <span>Arsipkan</span>
            </button>
          )}
        </div>

        {confirmArchive && (
          <div className="rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-3.5">
            <p className="text-[13px] font-medium text-[var(--kf-text-primary)]">
              Arsipkan dompet {wallet.name}? Riwayat transaksi tetap tersimpan dan dompet bisa dipulihkan kapan saja.
            </p>
            <div className="mt-3 flex gap-2">
              <button
                type="button"
                disabled={isMutating}
                onClick={() => void handleArchive()}
                className="flex min-h-[40px] flex-1 items-center justify-center rounded-xl bg-[#DC2626] px-3 text-[13px] font-semibold text-white"
              >
                {isMutating ? 'Mengarsipkan...' : 'Ya, Arsipkan'}
              </button>
              <button
                type="button"
                disabled={isMutating}
                onClick={() => setConfirmArchive(false)}
                className="kf-card flex min-h-[40px] flex-1 items-center justify-center rounded-xl px-3 text-[13px] font-semibold text-[var(--kf-text-primary)]"
              >
                Batal
              </button>
            </div>
          </div>
        )}

        {errorMessage && <ErrorBanner message={errorMessage} />}

        {/* Wallet Mutations */}
        <div className="space-y-2.5 pt-1">
          <h3 className="text-[15px] font-semibold text-[var(--kf-text-primary)]">
            Riwayat Mutasi Dompet
          </h3>

          {isLoadingTx && walletTransactions.length === 0 ? (
            <SkeletonCard height={110} label="Memuat riwayat mutasi dompet" />
          ) : walletTransactions.length === 0 ? (
            <EmptyStateCard
              icon={Receipt}
              title="Belum ada mutasi"
              message="Transaksi yang menggunakan dompet ini akan tampil di sini."
            />
          ) : (
            <TransactionListSection
              transactions={walletTransactions}
              walletById={walletById}
              categoryById={categoryById}
              isBalanceHidden={isBalanceHidden}
              onSelectTransaction={(tx) => {
                onClose();
                onSelectTransaction(tx);
              }}
            />
          )}
        </div>
      </div>
    </BottomSheet>
  );
}
