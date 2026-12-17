interface SkeletonCardProps {
  height?: number;
  label?: string;
}

export function SkeletonCard({ height = 120, label = 'Memuat data' }: SkeletonCardProps) {
  return (
    <div
      role="status"
      aria-label={label}
      className="kf-card flex flex-col justify-center gap-3 rounded-[24px] p-[18px]"
      style={{ minHeight: height }}
    >
      <span className="sr-only">{label}</span>
      <div className="h-3.5 w-28 animate-pulse rounded-md bg-[var(--kf-bg-inset)]" />
      <div className="h-6 w-48 animate-pulse rounded-lg bg-[var(--kf-bg-inset)]" />
      <div className="h-4 w-full animate-pulse rounded-md bg-[var(--kf-bg-inset)]" />
    </div>
  );
}
