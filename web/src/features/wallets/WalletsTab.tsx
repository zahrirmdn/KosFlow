import { useState } from 'react';
import {
  Archive,
  ChevronDown,
  ChevronUp,
  Plus,
  RotateCcw,
  Wallet,
} from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError } from '../../lib/api';
import { formatCardNumberMask, formatRupiah } from '../../lib/format';
import { resolveWalletInstitution, walletTypeLabel } from '../../lib/institutions';
import type { TransactionDTO, WalletDTO } from '../../lib/types';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { StackedWalletPocket } from './StackedWalletPocket';
import { WalletBrandBadge } from './WalletBrandBadge';
import { WalletDetailSheet } from './WalletDetailSheet';
import { WalletFormSheet } from './WalletFormSheet';

interface WalletsTabProps {
  onQuickTransaction: (type: 'expense' | 'transfer', walletId: string) => void;
  onSelectTransaction: (tx: TransactionDTO) => void;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

export function WalletsTab({
  onQuickTransaction,
  onSelectTransaction,
  onShowFeedback,
}: WalletsTabProps) {
  const {
    wallets,
    archivedWallets,
    isLoading,
    errorMessage,
    refreshAll,
    updateWallet,
  } = useFinanceStore();
  const { isBalanceHidden, toggleBalanceHidden } = useThemeStore();

  const [selectedWalletId, setSelectedWalletId] = useState<string | null>(null);
  const [formOpen, setFormOpen] = useState(false);
  const [editingWallet, setEditingWallet] = useState<WalletDTO | null>(null);
  const [detailWallet, setDetailWallet] = useState<WalletDTO | null>(null);
  const [allWalletsOpen, setAllWalletsOpen] = useState(false);
  const [archivedExpanded, setArchivedExpanded] = useState(false);
  const [restoringWalletId, setRestoringWalletId] = useState<string | null>(null);

  const handleSetDefault = async (wallet: WalletDTO) => {
    try {
      await updateWallet(wallet.id, { isDefault: true });
      setSelectedWalletId(wallet.id);
      onShowFeedback(
        'success',
        'Dompet Default Diubah',
        `${wallet.name} kini menjadi dompet default Anda.`
      );
    } catch (err) {
      onShowFeedback(
        'error',
        'Gagal Mengubah Default',
        err instanceof ApiClientError ? err.message : 'Terjadi kesalahan saat memperbarui dompet.'
      );
    }
  };

  const handleRestoreWallet = async (wallet: WalletDTO) => {
    setRestoringWalletId(wallet.id);
    try {
      const restored = await updateWallet(wallet.id, { isArchived: false });
      setSelectedWalletId(restored.id);
      onShowFeedback(
        'success',
        'Dompet Dipulihkan',
        `Dompet ${restored.name} kembali aktif di daftar dompet Anda.`
      );
    } catch (err) {
      onShowFeedback(
        'error',
        'Gagal Memulihkan Dompet',
        err instanceof ApiClientError ? err.message : 'Silakan coba beberapa saat lagi.'
      );
    } finally {
      setRestoringWalletId(null);
    }
  };

  if (isLoading) {
    return (
      <section aria-label="Tab Dompet" className="space-y-4">
        <SkeletonCard height={240} label="Memuat daftar dompet" />
        <SkeletonCard height={110} label="Memuat aksi dompet" />
      </section>
    );
  }

  return (
    <section aria-label="Tab Dompet" className="space-y-5">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h1 className="text-[22px] font-bold text-[var(--kf-text-primary)]">Dompet</h1>
          <p className="text-[12.5px] text-[var(--kf-text-secondary)]">
            {wallets.length} dompet aktif
          </p>
        </div>

        <button
          type="button"
          onClick={() => {
            setEditingWallet(null);
            setFormOpen(true);
          }}
          className="flex min-h-[44px] items-center gap-1.5 rounded-full bg-[#006BE6] px-4 text-[13.5px] font-semibold text-white shadow-[0_6px_14px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#005EC9] active:scale-95"
        >
          <Plus className="h-4 w-4" strokeWidth={2.4} aria-hidden="true" />
          <span>Tambah Dompet</span>
        </button>
      </div>

      {errorMessage && (
        <ErrorBanner message={errorMessage} onRetry={() => void refreshAll()} />
      )}

      {wallets.length === 0 ? (
        <EmptyStateCard
          icon={Wallet}
          title="Belum ada dompet aktif"
          message="Tambahkan rekening bank, e-wallet, atau uang tunai untuk mulai mencatat saldo."
          actionLabel="Tambah Dompet"
          onAction={() => {
            setEditingWallet(null);
            setFormOpen(true);
          }}
        />
      ) : (
        <StackedWalletPocket
          wallets={wallets}
          selectedWalletId={selectedWalletId}
          onSelectWallet={setSelectedWalletId}
          isBalanceHidden={isBalanceHidden}
          onToggleBalanceHidden={toggleBalanceHidden}
          onQuickRecord={(w) => onQuickTransaction('expense', w.id)}
          onQuickTransfer={(w) => onQuickTransaction('transfer', w.id)}
          onEditWallet={(w) => {
            setEditingWallet(w);
            setFormOpen(true);
          }}
          onOpenDetail={(w) => setDetailWallet(w)}
          onSetDefault={(w) => void handleSetDefault(w)}
          onOpenAllWallets={() => setAllWalletsOpen(true)}
        />
      )}

      {/* Collapsible Archived Wallets */}
      {archivedWallets.length > 0 && (
        <div className="kf-card overflow-hidden rounded-[22px]">
          <button
            type="button"
            aria-expanded={archivedExpanded}
            onClick={() => setArchivedExpanded((prev) => !prev)}
            className="flex min-h-[54px] w-full items-center justify-between gap-3 px-4 py-3 text-left transition-colors hover:bg-[var(--kf-bg-inset)]/60"
          >
            <div className="flex items-center gap-2.5">
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]">
                <Archive className="h-4 w-4" aria-hidden="true" />
              </span>
              <div>
                <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                  Dompet Diarsipkan ({archivedWallets.length})
                </p>
                <p className="text-[12px] text-[var(--kf-text-secondary)]">
                  Pulihkan dompet kapan saja dengan 1 tap
                </p>
              </div>
            </div>
            {archivedExpanded ? (
              <ChevronUp className="h-4 w-4 text-[var(--kf-text-secondary)]" aria-hidden="true" />
            ) : (
              <ChevronDown className="h-4 w-4 text-[var(--kf-text-secondary)]" aria-hidden="true" />
            )}
          </button>

          {archivedExpanded && (
            <div className="divide-y divide-[var(--kf-border-subtle)] border-t border-[var(--kf-border-subtle)]">
              {archivedWallets.map((wallet) => {
                const inst = resolveWalletInstitution(wallet);
                const isRestoring = restoringWalletId === wallet.id;
                return (
                  <div
                    key={wallet.id}
                    className="flex items-center justify-between gap-3 px-4 py-3"
                  >
                    <div className="flex min-w-0 items-center gap-3">
                      <WalletBrandBadge institution={inst} size="sm" />
                      <div className="min-w-0">
                        <p className="truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                          {wallet.name}
                        </p>
                        <p className="kf-tabular text-[12.5px] text-[var(--kf-text-secondary)]">
                          {formatRupiah(wallet.balanceIdr, { hidden: isBalanceHidden })}
                        </p>
                      </div>
                    </div>

                    <button
                      type="button"
                      disabled={isRestoring}
                      onClick={() => void handleRestoreWallet(wallet)}
                      className="flex min-h-[40px] shrink-0 items-center gap-1.5 rounded-xl bg-[#006BE6] px-3 text-[12.5px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-95 disabled:opacity-60"
                    >
                      <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>{isRestoring ? 'Memulihkan...' : 'Pulihkan'}</span>
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* All Wallets Selector Sheet */}
      <BottomSheet
        open={allWalletsOpen}
        onClose={() => setAllWalletsOpen(false)}
        title="Semua Dompet Aktif"
        subtitle="Pilih dompet untuk diletakkan di kartu utama."
      >
        <div className="space-y-2.5">
          {wallets.map((wallet) => {
            const inst = resolveWalletInstitution(wallet);
            const mask = formatCardNumberMask(wallet.cardNumber, {
              hidden: isBalanceHidden,
              fullWhenVisible: false,
            });
            return (
              <button
                key={wallet.id}
                type="button"
                onClick={() => {
                  setSelectedWalletId(wallet.id);
                  setAllWalletsOpen(false);
                }}
                className="kf-card flex min-h-[64px] w-full items-center justify-between gap-3 rounded-2xl px-4 py-3 text-left transition-colors hover:bg-[var(--kf-bg-inset)]/60"
              >
                <div className="flex min-w-0 items-center gap-3">
                  <WalletBrandBadge institution={inst} />
                  <div className="min-w-0">
                    <p className="truncate text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
                      {wallet.name}
                    </p>
                    <p className="truncate text-[12px] text-[var(--kf-text-secondary)]">
                      {inst.displayName} ({walletTypeLabel(wallet.type)})
                      {mask ? ` ${mask}` : ''}
                    </p>
                  </div>
                </div>
                <div className="shrink-0 text-right">
                  <p className="kf-tabular text-[14.5px] font-bold text-[var(--kf-text-primary)]">
                    {formatRupiah(wallet.balanceIdr, { hidden: isBalanceHidden })}
                  </p>
                  {wallet.isDefault && (
                    <span className="text-[11px] font-semibold text-[var(--kf-accent-text)]">
                      Default
                    </span>
                  )}
                </div>
              </button>
            );
          })}
        </div>
      </BottomSheet>

      {/* Add / Edit Wallet Sheet */}
      <WalletFormSheet
        open={formOpen}
        editingWallet={editingWallet}
        onClose={() => setFormOpen(false)}
        onSuccess={(title, message, wallet) => {
          setSelectedWalletId(wallet.id);
          onShowFeedback('success', title, message);
        }}
      />

      {/* Wallet Detail Sheet */}
      <WalletDetailSheet
        open={Boolean(detailWallet)}
        wallet={
          detailWallet
            ? wallets.find((w) => w.id === detailWallet.id) ?? detailWallet
            : null
        }
        onClose={() => setDetailWallet(null)}
        onEditWallet={(w) => {
          setEditingWallet(w);
          setFormOpen(true);
        }}
        onSelectTransaction={onSelectTransaction}
        onActionFeedback={onShowFeedback}
      />
    </section>
  );
}
