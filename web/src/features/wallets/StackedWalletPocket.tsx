import { useState } from 'react';
import {
  ArrowLeftRight,
  ChevronRight,
  Eye,
  EyeOff,
  Info,
  Pencil,
  Plus,
} from 'lucide-react';
import { formatCardNumberMask, formatRupiah } from '../../lib/format';
import { resolveWalletInstitution, walletTypeLabel } from '../../lib/institutions';
import type { WalletDTO } from '../../lib/types';
import { WalletBrandBadge } from './WalletBrandBadge';

interface StackedWalletPocketProps {
  wallets: WalletDTO[];
  selectedWalletId: string | null;
  onSelectWallet: (walletId: string) => void;
  isBalanceHidden: boolean;
  onToggleBalanceHidden: () => void;
  onQuickRecord: (wallet: WalletDTO) => void;
  onQuickTransfer: (wallet: WalletDTO) => void;
  onEditWallet: (wallet: WalletDTO) => void;
  onOpenDetail: (wallet: WalletDTO) => void;
  onSetDefault: (wallet: WalletDTO) => void;
  onOpenAllWallets: () => void;
}

const MAX_VISIBLE_CARDS = 4;
const PEEK_STEP_PX = 42;
const PEEK_RAISE_PX = 24;
const CARD_HEIGHT_PX = 178;
const POCKET_HEIGHT_PX = 122;

export function StackedWalletPocket({
  wallets,
  selectedWalletId,
  onSelectWallet,
  isBalanceHidden,
  onToggleBalanceHidden,
  onQuickRecord,
  onQuickTransfer,
  onEditWallet,
  onOpenDetail,
  onSetDefault,
  onOpenAllWallets,
}: StackedWalletPocketProps) {
  const [raisedWalletId, setRaisedWalletId] = useState<string | null>(null);

  if (wallets.length === 0) return null;

  const frontWallet =
    wallets.find((w) => w.id === selectedWalletId) ??
    wallets.find((w) => w.isDefault) ??
    wallets[0]!;

  const visibleCards = [
    frontWallet,
    ...wallets.filter((w) => w.id !== frontWallet.id).slice(0, MAX_VISIBLE_CARDS - 1),
  ];

  const activeRaisedWallet =
    visibleCards.find((w) => w.id === raisedWalletId) ?? frontWallet;

  const extraTopHeight = Math.max(0, visibleCards.length - 1) * PEEK_STEP_PX;
  const raiseHeadroom = visibleCards.length > 1 ? PEEK_RAISE_PX : 0;
  const containerHeight = CARD_HEIGHT_PX + 34 + extraTopHeight + raiseHeadroom;

  const handleCardTap = (wallet: WalletDTO, isFront: boolean) => {
    if (isFront) {
      if (raisedWalletId && raisedWalletId !== wallet.id) {
        setRaisedWalletId(null);
        return;
      }
      if (raisedWalletId === wallet.id) {
        setRaisedWalletId(null);
        onOpenDetail(wallet);
      } else {
        setRaisedWalletId(wallet.id);
      }
      return;
    }

    if (raisedWalletId === wallet.id) {
      setRaisedWalletId(null);
      onSelectWallet(wallet.id);
      onOpenDetail(wallet);
    } else {
      setRaisedWalletId(wallet.id);
      onSelectWallet(wallet.id);
    }
  };

  return (
    <div className="space-y-3">
      <div className="relative flex w-full items-end justify-center" style={{ height: containerHeight }}>
        {visibleCards.map((wallet, depthIndex) => {
          const institution = resolveWalletInstitution(wallet);
          const isFront = depthIndex === 0;
          const isRaised = raisedWalletId === wallet.id;
          const bottomOffset =
            depthIndex * PEEK_STEP_PX + 34 + (isRaised ? (isFront ? 10 : PEEK_RAISE_PX) : 0);
          const horizontalInset = isRaised
            ? Math.max(0, depthIndex * 7 - 4)
            : depthIndex * 7;

          const cardMask = formatCardNumberMask(wallet.cardNumber, {
            hidden: isBalanceHidden,
            fullWhenVisible: false,
          });

          const primaryTextColor = institution.isLightSurface ? '#111318' : '#FFFFFF';
          const secondaryTextColor = institution.isLightSurface
            ? 'rgba(17, 19, 24, 0.72)'
            : 'rgba(255, 255, 255, 0.78)';

          return (
            <button
              key={wallet.id}
              type="button"
              onClick={() => handleCardTap(wallet, isFront)}
              aria-label={
                isRaised
                  ? `${wallet.name}, ketuk lagi untuk membuka detail dompet`
                  : `${wallet.name}, saldo ${formatRupiah(wallet.balanceIdr, { hidden: isBalanceHidden })}, ketuk untuk sorot kartu`
              }
              className="absolute inset-x-0 text-left transition-all duration-300 ease-out focus-visible:ring-2 focus-visible:ring-[#0A84FF]"
              style={{
                height: CARD_HEIGHT_PX,
                bottom: bottomOffset,
                left: horizontalInset,
                right: horizontalInset,
                zIndex: visibleCards.length - depthIndex,
                borderRadius: 22,
                background: `linear-gradient(135deg, ${institution.gradientStart} 0%, ${institution.gradientEnd} 100%)`,
                border: isRaised
                  ? '1.5px solid #0A84FF'
                  : institution.isLightSurface
                    ? '1px solid rgba(17,19,24,0.09)'
                    : '1px solid rgba(255,255,255,0.2)',
                boxShadow: isRaised
                  ? '0 12px 24px rgba(10, 132, 255, 0.22)'
                  : isFront
                    ? '0 8px 18px rgba(0, 0, 0, 0.14)'
                    : '0 4px 10px rgba(0, 0, 0, 0.08)',
              }}
            >
              <div className="flex items-center gap-2.5 px-4 pt-3.5">
                <WalletBrandBadge
                  institution={institution}
                  onCardSurface
                  size={isFront ? 'md' : 'sm'}
                />

                <div className="min-w-0 flex-1">
                  <p
                    className="truncate font-semibold leading-tight"
                    style={{
                      fontSize: isFront ? 15 : 13.5,
                      color: primaryTextColor,
                    }}
                  >
                    {wallet.name}
                  </p>
                  {isFront && (
                    <p
                      className="truncate text-[11.5px] font-medium"
                      style={{ color: secondaryTextColor }}
                    >
                      {institution.displayName} ({walletTypeLabel(wallet.type)})
                    </p>
                  )}
                </div>

                {isRaised && !isFront ? (
                  <span className="shrink-0 rounded-full bg-[#006BE6] px-2.5 py-0.5 text-[11px] font-semibold text-white">
                    Detail
                  </span>
                ) : cardMask ? (
                  <span
                    className="kf-tabular shrink-0 font-mono text-[12px] font-semibold"
                    style={{ color: isFront ? primaryTextColor : secondaryTextColor }}
                  >
                    {cardMask}
                  </span>
                ) : (
                  !isFront && (
                    <span
                      className="shrink-0 text-[11px] font-medium"
                      style={{ color: secondaryTextColor }}
                    >
                      {walletTypeLabel(wallet.type)}
                    </span>
                  )
                )}
              </div>
            </button>
          );
        })}

        {/* Foreground Matte Obsidian Leather Pocket */}
        <div
          className="absolute inset-x-0 bottom-0 overflow-hidden"
          style={{
            height: POCKET_HEIGHT_PX,
            zIndex: visibleCards.length + 5,
            borderBottomLeftRadius: 26,
            borderBottomRightRadius: 26,
            borderTopLeftRadius: 6,
            borderTopRightRadius: 6,
            filter: 'drop-shadow(0 10px 22px rgba(0,0,0,0.24))',
          }}
        >
          <svg
            viewBox="0 0 400 122"
            preserveAspectRatio="none"
            className="absolute inset-0 h-full w-full"
            aria-hidden="true"
          >
            <defs>
              <linearGradient id="kfWalletPocketGrad" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stopColor="#262932" />
                <stop offset="45%" stopColor="#1F1F24" />
                <stop offset="100%" stopColor="#141418" />
              </linearGradient>
            </defs>
            <path
              d="M 0,0 L 128,0 C 160,0 166,24 200,24 C 234,24 240,0 272,0 L 400,0 L 400,122 L 0,122 Z"
              fill="url(#kfWalletPocketGrad)"
            />
            <path
              d="M 6,6 L 128,6 C 157,6 164,29 200,29 C 236,29 243,6 272,6 L 394,6 L 394,116 L 6,116 Z"
              fill="none"
              stroke="rgba(255,255,255,0.16)"
              strokeWidth="1.2"
              strokeDasharray="4 4"
            />
          </svg>

          <div className="relative flex h-full flex-col justify-end px-5 pb-4 pt-7">
            <div className="flex items-center justify-between gap-2">
              <span className="truncate text-[12px] font-medium text-white/70">
                Saldo {frontWallet.name}
              </span>

              {frontWallet.isDefault ? (
                <span className="shrink-0 rounded-full bg-[#006BE6] px-2.5 py-0.5 text-[11px] font-semibold text-white">
                  Default
                </span>
              ) : (
                <button
                  type="button"
                  onClick={() => onSetDefault(frontWallet)}
                  className="shrink-0 rounded-full bg-white/14 px-2.5 py-1 text-[11px] font-semibold text-white/90 transition-colors hover:bg-white/22"
                >
                  Jadikan Default
                </button>
              )}
            </div>

            <div className="mt-1 flex items-center gap-2.5">
              <p className="kf-tabular truncate text-[26px] font-bold leading-tight text-white">
                {formatRupiah(frontWallet.balanceIdr, { hidden: isBalanceHidden })}
              </p>

              <button
                type="button"
                onClick={onToggleBalanceHidden}
                aria-label={isBalanceHidden ? 'Tampilkan saldo dompet' : 'Sembunyikan saldo dompet'}
                className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-white/14 text-white/90 transition-colors hover:bg-white/22"
              >
                {isBalanceHidden ? (
                  <EyeOff className="h-3.5 w-3.5" aria-hidden="true" />
                ) : (
                  <Eye className="h-3.5 w-3.5" aria-hidden="true" />
                )}
              </button>
            </div>
          </div>
        </div>
      </div>

      {/* Quick Actions for Selected / Highlighted Card */}
      <div className="grid grid-cols-4 gap-2" role="group" aria-label={`Aksi cepat untuk ${activeRaisedWallet.name}`}>
        <button
          type="button"
          onClick={() => onQuickRecord(activeRaisedWallet)}
          className="kf-card flex min-h-[60px] flex-col items-center justify-center gap-1 rounded-[16px] px-1 py-2 text-[var(--kf-text-primary)] transition-transform active:scale-95"
        >
          <Plus className="h-4 w-4 text-[var(--kf-accent-text)]" strokeWidth={2.3} aria-hidden="true" />
          <span className="text-[11.5px] font-semibold">Catat</span>
        </button>

        <button
          type="button"
          onClick={() => onQuickTransfer(activeRaisedWallet)}
          className="kf-card flex min-h-[60px] flex-col items-center justify-center gap-1 rounded-[16px] px-1 py-2 text-[var(--kf-text-primary)] transition-transform active:scale-95"
        >
          <ArrowLeftRight className="h-4 w-4 text-[var(--kf-text-primary)]" strokeWidth={2.1} aria-hidden="true" />
          <span className="text-[11.5px] font-semibold">Transfer</span>
        </button>

        <button
          type="button"
          onClick={() => onEditWallet(activeRaisedWallet)}
          className="kf-card flex min-h-[60px] flex-col items-center justify-center gap-1 rounded-[16px] px-1 py-2 text-[var(--kf-text-primary)] transition-transform active:scale-95"
        >
          <Pencil className="h-4 w-4 text-[var(--kf-text-primary)]" strokeWidth={2.1} aria-hidden="true" />
          <span className="text-[11.5px] font-semibold">Edit</span>
        </button>

        <button
          type="button"
          onClick={() => onOpenDetail(activeRaisedWallet)}
          className="kf-card flex min-h-[60px] flex-col items-center justify-center gap-1 rounded-[16px] px-1 py-2 text-[var(--kf-text-primary)] transition-transform active:scale-95"
        >
          <Info className="h-4 w-4 text-[var(--kf-text-primary)]" strokeWidth={2.1} aria-hidden="true" />
          <span className="text-[11.5px] font-semibold">Detail</span>
        </button>
      </div>

      {wallets.length > 1 && (
        <div className="flex justify-center">
          <button
            type="button"
            onClick={onOpenAllWallets}
            className="inline-flex min-h-[40px] items-center gap-1 rounded-full px-3 text-[13px] font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]"
          >
            <span>Lihat semua dompet ({wallets.length})</span>
            <ChevronRight className="h-3.5 w-3.5" aria-hidden="true" />
          </button>
        </div>
      )}
    </div>
  );
}
