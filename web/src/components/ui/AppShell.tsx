import { useEffect, useState, type ReactNode } from 'react';
import { WifiOff } from 'lucide-react';

interface AppShellProps {
  children: ReactNode;
  hasTabBar?: boolean;
  isOfflineFallback?: boolean;
  className?: string;
}

export function AppShell({
  children,
  hasTabBar = false,
  isOfflineFallback = false,
  className = '',
}: AppShellProps) {
  const [isOnline, setIsOnline] = useState<boolean>(() =>
    typeof navigator === 'undefined' ? true : navigator.onLine
  );

  useEffect(() => {
    const handleOnline = () => setIsOnline(true);
    const handleOffline = () => setIsOnline(false);
    window.addEventListener('online', handleOnline);
    window.addEventListener('offline', handleOffline);
    return () => {
      window.removeEventListener('online', handleOnline);
      window.removeEventListener('offline', handleOffline);
    };
  }, []);

  const showOfflineBanner = !isOnline || isOfflineFallback;

  return (
    <div className="min-h-dvh w-full bg-[var(--kf-bg-canvas)] md:flex md:justify-center md:px-4 md:py-5">
      <div
        className={`relative flex min-h-dvh w-full flex-col bg-[var(--kf-bg-canvas)] text-[var(--kf-text-primary)] md:min-h-[calc(100dvh-2.5rem)] md:max-w-[430px] md:overflow-x-clip md:rounded-[36px] md:border md:border-[var(--kf-border-subtle)] md:shadow-[0_18px_50px_rgba(0,0,0,0.08)] ${className}`}
        style={{
          paddingLeft: 'env(safe-area-inset-left)',
          paddingRight: 'env(safe-area-inset-right)',
        }}
      >
        {showOfflineBanner && (
          <div
            role="status"
            aria-live="polite"
            className="mx-5 mt-[calc(12px+env(safe-area-inset-top))] flex items-center gap-2.5 rounded-2xl border border-[#F59E0B]/35 bg-[var(--kf-warning-bg)] px-3.5 py-2.5 text-[13px] font-medium text-[var(--kf-warning-text)]"
          >
            <WifiOff className="h-4 w-4 shrink-0" aria-hidden="true" />
            <span>
              {!isOnline
                ? 'Mode Offline: Periksa koneksi internet Anda'
                : 'Mode Offline: Menampilkan data terakhir'}
            </span>
          </div>
        )}

        <div
          className={`flex-1 ${
            hasTabBar
              ? 'pb-[calc(104px+env(safe-area-inset-bottom))]'
              : 'pb-[calc(20px+env(safe-area-inset-bottom))]'
          }`}
        >
          {children}
        </div>
      </div>
    </div>
  );
}
