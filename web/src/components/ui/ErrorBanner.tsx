import { AlertTriangle } from 'lucide-react';

interface ErrorBannerProps {
  message: string;
  onRetry?: () => void;
}

export function ErrorBanner({ message, onRetry }: ErrorBannerProps) {
  return (
    <div
      role="alert"
      className="flex items-center gap-2.5 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-3.5 text-left"
    >
      <AlertTriangle
        className="h-4 w-4 shrink-0 text-[var(--kf-danger-text)]"
        aria-hidden="true"
      />
      <p className="flex-1 text-[13px] leading-snug text-[var(--kf-text-primary)]">{message}</p>
      {onRetry && (
        <button
          type="button"
          onClick={onRetry}
          className="min-h-[36px] shrink-0 rounded-lg px-2.5 text-[12.5px] font-semibold text-[var(--kf-accent-text)] hover:underline"
        >
          Coba Lagi
        </button>
      )}
    </div>
  );
}
