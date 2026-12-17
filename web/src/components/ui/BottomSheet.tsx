import { useEffect, useId, type ReactNode } from 'react';
import { X } from 'lucide-react';

interface BottomSheetProps {
  open: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  children: ReactNode;
  footer?: ReactNode;
}

export function BottomSheet({
  open,
  onClose,
  title,
  subtitle,
  children,
  footer,
}: BottomSheetProps) {
  const titleId = useId();

  useEffect(() => {
    if (!open) return;

    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        onClose();
      }
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [open, onClose]);

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center sm:items-center sm:p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby={titleId}
    >
      <div
        className="fixed inset-0 bg-black/35 backdrop-blur-md transition-opacity"
        onClick={onClose}
        aria-hidden="true"
      />

      <div
        className="kf-animate-sheet-up relative z-10 flex max-h-[92dvh] w-full max-w-[430px] flex-col overflow-hidden rounded-t-[30px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-canvas)] text-[var(--kf-text-primary)] shadow-[0_-8px_32px_rgba(0,0,0,0.16)] sm:rounded-[30px]"
      >
        <div
          className="pointer-events-none absolute inset-x-0 top-0 h-28"
          style={{
            background:
              'linear-gradient(180deg, rgba(10,132,255,0.08) 0%, rgba(10,132,255,0) 100%)',
          }}
          aria-hidden="true"
        />

        <div className="relative flex flex-col px-5 pt-3">
          <div
            className="mx-auto mb-3 h-1.5 w-10 rounded-full bg-[var(--kf-border-subtle)]"
            style={{ backgroundColor: 'var(--kf-text-tertiary)', opacity: 0.35 }}
            aria-hidden="true"
          />

          <div className="flex items-start justify-between gap-3 pb-3">
            <div className="min-w-0">
              <h2
                id={titleId}
                className="text-[20px] font-bold leading-snug text-[var(--kf-text-primary)]"
              >
                {title}
              </h2>
              {subtitle && (
                <p className="mt-0.5 text-[13.5px] leading-relaxed text-[var(--kf-text-secondary)]">
                  {subtitle}
                </p>
              )}
            </div>

            <button
              type="button"
              onClick={onClose}
              aria-label="Tutup"
              className="kf-card flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
            >
              <X className="h-[18px] w-[18px]" strokeWidth={2.2} aria-hidden="true" />
            </button>
          </div>
        </div>

        <div className="relative flex-1 overflow-y-auto px-5 pb-5">{children}</div>

        {footer && (
          <div
            className="relative border-t border-[var(--kf-border-subtle)] bg-[var(--kf-bg-canvas)] px-5 pt-3"
            style={{ paddingBottom: 'calc(16px + env(safe-area-inset-bottom))' }}
          >
            {footer}
          </div>
        )}
      </div>
    </div>
  );
}
