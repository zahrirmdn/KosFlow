import { useEffect, useId, type ReactNode } from 'react';
import { Check, Smartphone, X } from 'lucide-react';

export type FeedbackKind = 'success' | 'error' | 'coming-soon';

export interface FeedbackOverlayProps {
  open: boolean;
  kind: FeedbackKind;
  title: string;
  message: string;
  primaryButtonLabel?: string;
  onPrimaryAction?: () => void;
  secondaryButtonLabel?: string;
  onClose: () => void;
  iconSlot?: ReactNode;
}

function ScallopedSealBadge({
  kind,
  iconSlot,
}: {
  kind: FeedbackKind;
  iconSlot?: ReactNode;
}) {
  const sealColor =
    kind === 'success'
      ? 'text-[#D9F99D] dark:text-[#22C55E]/25'
      : kind === 'error'
        ? 'text-[#FEE2E2] dark:text-[#EF4444]/22'
        : 'text-[var(--kf-bg-inset)]';

  const glyphColor =
    kind === 'success'
      ? 'text-[#15803D] dark:text-[#4ADE80]'
      : kind === 'error'
        ? 'text-[#B91C1C] dark:text-[#F87171]'
        : 'text-[var(--kf-text-primary)]';

  return (
    <div className="kf-animate-seal relative mx-auto mb-4 flex h-[84px] w-[84px] items-center justify-center">
      <svg
        viewBox="0 0 100 100"
        className={`h-full w-full ${sealColor}`}
        fill="currentColor"
        aria-hidden="true"
      >
        <path d="M50 4 L58 10 L68 7 L73 16 L84 17 L85 27 L94 33 L91 43 L97 52 L90 60 L92 70 L83 75 L81 85 L71 86 L65 95 L55 92 L46 97 L38 90 L28 93 L23 84 L13 82 L12 72 L4 66 L7 56 L2 47 L9 39 L7 29 L16 24 L18 14 L28 13 L34 4 L44 8 Z" />
      </svg>
      <div className={`absolute inset-0 flex items-center justify-center ${glyphColor}`}>
        {iconSlot ??
          (kind === 'success' ? (
            <Check className="h-9 w-9" strokeWidth={3} aria-hidden="true" />
          ) : kind === 'error' ? (
            <X className="h-9 w-9" strokeWidth={3} aria-hidden="true" />
          ) : (
            <Smartphone className="h-8 w-8" strokeWidth={2.1} aria-hidden="true" />
          ))}
      </div>
    </div>
  );
}

export function FeedbackOverlay({
  open,
  kind,
  title,
  message,
  primaryButtonLabel,
  onPrimaryAction,
  secondaryButtonLabel,
  onClose,
  iconSlot,
}: FeedbackOverlayProps) {
  const titleId = useId();

  useEffect(() => {
    if (!open) return;
    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  const resolvedPrimaryLabel =
    primaryButtonLabel ??
    (kind === 'error' ? 'Coba Lagi' : kind === 'coming-soon' ? 'Lanjutkan dengan Email' : 'Selesai');

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center px-4 sm:items-center"
      style={{ paddingBottom: 'calc(24px + env(safe-area-inset-bottom))' }}
      role="dialog"
      aria-modal="true"
      aria-labelledby={titleId}
    >
      <div
        className="fixed inset-0 bg-black/30 backdrop-blur-md"
        onClick={onClose}
        aria-hidden="true"
      />

      <div className="kf-animate-card-pop kf-card relative z-10 w-full max-w-[390px] rounded-[32px] px-6 pb-5 pt-6 text-center shadow-[0_14px_38px_rgba(0,0,0,0.16)]">
        <ScallopedSealBadge kind={kind} iconSlot={iconSlot} />

        <h2 id={titleId} className="text-[22px] font-bold text-[var(--kf-text-primary)]">
          {title}
        </h2>
        <p className="mx-auto mt-2 max-w-[300px] text-[14px] leading-relaxed text-[var(--kf-text-secondary)]">
          {message}
        </p>

        <div className="mt-6 flex flex-col gap-2.5">
          <button
            type="button"
            onClick={() => {
              if (onPrimaryAction) {
                onPrimaryAction();
              } else {
                onClose();
              }
            }}
            className={`flex h-[50px] w-full items-center justify-center rounded-2xl text-[18px] font-semibold transition-transform active:scale-[0.98] ${
              kind === 'coming-soon' || (kind === 'error' && onPrimaryAction)
                ? 'bg-[#0A84FF] text-white hover:bg-[#0077ED]'
                : 'bg-[#1C1F26] text-white hover:bg-[#2A2E38] dark:bg-[#F4F4F6] dark:text-[#111318] dark:hover:bg-white'
            }`}
          >
            {resolvedPrimaryLabel}
          </button>

          {secondaryButtonLabel && (
            <button
              type="button"
              onClick={onClose}
              className="flex h-11 w-full items-center justify-center rounded-xl text-[14px] font-semibold text-[var(--kf-text-secondary)] transition-colors hover:text-[var(--kf-text-primary)]"
            >
              {secondaryButtonLabel}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
