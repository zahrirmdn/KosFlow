interface StripedProgressBarProps {
  progress: number; // 0 .. 1
  label?: string;
}

export function StripedProgressBar({ progress, label }: StripedProgressBarProps) {
  const clamped = Math.min(Math.max(Number.isFinite(progress) ? progress : 0, 0), 1);
  const percent = Math.round(clamped * 100);

  return (
    <div
      role="progressbar"
      aria-label={label ?? 'Progres'}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={percent}
      className="kf-striped-track relative h-5 w-full overflow-hidden rounded-full"
    >
      <div
        className="relative flex h-full items-center justify-end rounded-full bg-[#0A84FF] pr-[3px] transition-[width] duration-300"
        style={{ width: `max(22px, ${percent}%)` }}
      >
        <span className="flex h-3.5 w-3.5 items-center justify-center rounded-full bg-white">
          <span className="h-2 w-2 rounded-full bg-[#0A84FF]" />
        </span>
      </div>
    </div>
  );
}
