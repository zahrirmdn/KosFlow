import type { LucideIcon } from 'lucide-react';

interface EmptyStateCardProps {
  icon: LucideIcon;
  title: string;
  message: string;
  actionLabel?: string;
  onAction?: () => void;
}

export function EmptyStateCard({
  icon: Icon,
  title,
  message,
  actionLabel,
  onAction,
}: EmptyStateCardProps) {
  return (
    <div className="kf-card flex flex-col items-center rounded-[24px] p-6 text-center">
      <div className="mb-3 flex h-[52px] w-[52px] items-center justify-center rounded-full bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]">
        <Icon className="h-[22px] w-[22px]" strokeWidth={2} aria-hidden="true" />
      </div>
      <h3 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">{title}</h3>
      <p className="mt-1.5 max-w-[290px] text-[13px] leading-relaxed text-[var(--kf-text-secondary)]">
        {message}
      </p>
      {actionLabel && onAction && (
        <button
          type="button"
          onClick={onAction}
          className="mt-4 flex min-h-[44px] items-center justify-center rounded-[14px] bg-[#006BE6] px-5 text-[14px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-[0.98]"
        >
          {actionLabel}
        </button>
      )}
    </div>
  );
}
