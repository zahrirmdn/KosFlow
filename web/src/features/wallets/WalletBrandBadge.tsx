import { Banknote, Building2, Wallet } from 'lucide-react';
import {
  CASH_CODE,
  CUSTOM_BANK_CODE,
  CUSTOM_EWALLET_CODE,
  type WalletInstitution,
} from '../../lib/institutions';

interface WalletBrandBadgeProps {
  institution: WalletInstitution;
  onCardSurface?: boolean;
  size?: 'sm' | 'md';
}

export function WalletBrandBadge({
  institution,
  onCardSurface = false,
  size = 'md',
}: WalletBrandBadgeProps) {
  const heightClass = size === 'sm' ? 'h-6 min-w-[34px] px-1.5 text-[10px]' : 'h-7 min-w-[40px] px-2 text-[11px]';

  if (institution.code === CASH_CODE) {
    return (
      <span
        className={`inline-flex items-center justify-center gap-1 rounded-lg font-bold tracking-tight ${heightClass}`}
        style={
          onCardSurface
            ? { backgroundColor: 'rgba(255,255,255,0.18)', color: '#FFFFFF' }
            : { backgroundColor: 'rgba(16,185,129,0.14)', color: 'var(--kf-success-text)' }
        }
        aria-hidden="true"
      >
        <Banknote className="h-3.5 w-3.5" strokeWidth={2.2} />
        <span>Rp</span>
      </span>
    );
  }

  if (institution.code === CUSTOM_BANK_CODE) {
    return (
      <span
        className={`inline-flex items-center justify-center rounded-lg font-bold ${heightClass}`}
        style={
          onCardSurface
            ? { backgroundColor: 'rgba(255,255,255,0.18)', color: '#FFFFFF' }
            : { backgroundColor: 'var(--kf-bg-inset)', color: 'var(--kf-text-secondary)' }
        }
        aria-hidden="true"
      >
        <Building2 className="h-3.5 w-3.5" strokeWidth={2.2} />
      </span>
    );
  }

  if (institution.code === CUSTOM_EWALLET_CODE) {
    return (
      <span
        className={`inline-flex items-center justify-center rounded-lg font-bold ${heightClass}`}
        style={
          onCardSurface
            ? { backgroundColor: 'rgba(255,255,255,0.18)', color: '#FFFFFF' }
            : { backgroundColor: 'rgba(10,132,255,0.12)', color: 'var(--kf-accent-text)' }
        }
        aria-hidden="true"
      >
        <Wallet className="h-3.5 w-3.5" strokeWidth={2.2} />
      </span>
    );
  }

  return (
    <span
      className={`inline-flex items-center justify-center rounded-lg font-extrabold tracking-tight ${heightClass}`}
      style={
        onCardSurface
          ? {
              backgroundColor: institution.isLightSurface
                ? 'rgba(255,255,255,0.72)'
                : 'rgba(255,255,255,0.18)',
              color: institution.isLightSurface ? institution.accentColor : '#FFFFFF',
              border: institution.isLightSurface
                ? '1px solid rgba(17,19,24,0.08)'
                : '1px solid rgba(255,255,255,0.2)',
            }
          : {
              background: `linear-gradient(135deg, ${institution.gradientStart}, ${institution.gradientEnd})`,
              color: institution.accentColor,
              border: '1px solid rgba(17,19,24,0.08)',
            }
      }
      aria-hidden="true"
    >
      {institution.shortMark}
    </span>
  );
}
