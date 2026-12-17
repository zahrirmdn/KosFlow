import { Home, ScanLine, UserCircle2, Users, Wallet } from 'lucide-react';

export type KosFlowTabId = 'home' | 'wallets' | 'groups' | 'profile';

interface FloatingPillTabBarProps {
  activeTab: KosFlowTabId;
  onSelectTab: (tab: KosFlowTabId) => void;
  onScanTap: () => void;
}

const LEFT_TABS: Array<{ id: KosFlowTabId; label: string; icon: typeof Home }> = [
  { id: 'home', label: 'Beranda', icon: Home },
  { id: 'wallets', label: 'Dompet', icon: Wallet },
];

const RIGHT_TABS: Array<{ id: KosFlowTabId; label: string; icon: typeof Home }> = [
  { id: 'groups', label: 'Grup Kos', icon: Users },
  { id: 'profile', label: 'Profil', icon: UserCircle2 },
];

export function FloatingPillTabBar({
  activeTab,
  onSelectTab,
  onScanTap,
}: FloatingPillTabBarProps) {
  const renderTabButton = (tab: { id: KosFlowTabId; label: string; icon: typeof Home }) => {
    const Icon = tab.icon;
    const isSelected = activeTab === tab.id;
    return (
      <button
        key={tab.id}
        type="button"
        onClick={() => onSelectTab(tab.id)}
        aria-current={isSelected ? 'page' : undefined}
        className={`relative flex h-12 min-w-0 flex-col items-center justify-center gap-0.5 rounded-full px-1 transition-colors duration-200 ${
          isSelected
            ? 'bg-white/16 text-white'
            : 'text-white/75 hover:bg-white/8 hover:text-white active:scale-95'
        }`}
      >
        <Icon className="h-[19px] w-[19px] shrink-0" strokeWidth={2.1} aria-hidden="true" />
        <span className="max-w-full truncate text-[10px] font-medium leading-tight">
          {tab.label}
        </span>
      </button>
    );
  };

  return (
    <div
      className="pointer-events-none fixed inset-x-0 z-30 flex justify-center px-4"
      style={{ bottom: 'calc(12px + env(safe-area-inset-bottom))' }}
    >
      <nav
        aria-label="Navigasi utama"
        className="pointer-events-auto grid w-full max-w-[398px] grid-cols-5 items-center gap-0.5 rounded-full border border-white/10 p-2 shadow-[0_10px_28px_rgba(0,0,0,0.24)]"
        style={{
          background:
            'linear-gradient(180deg, var(--kf-surface-dark-start) 0%, var(--kf-surface-dark-end) 100%)',
        }}
      >
        {LEFT_TABS.map(renderTabButton)}

        <div className="relative flex h-12 items-center justify-center">
          <button
            type="button"
            onClick={onScanTap}
            aria-label="Scan struk pengeluaran"
            className="absolute -top-4 flex h-[58px] w-[58px] items-center justify-center rounded-full border-[3px] border-[var(--kf-bg-canvas)] bg-[#0A84FF] text-white shadow-[0_6px_16px_rgba(10,132,255,0.34)] transition-transform duration-150 hover:scale-[1.03] active:scale-95"
          >
            <ScanLine className="h-6 w-6" strokeWidth={2.2} aria-hidden="true" />
          </button>
        </div>

        {RIGHT_TABS.map(renderTabButton)}
      </nav>
    </div>
  );
}
