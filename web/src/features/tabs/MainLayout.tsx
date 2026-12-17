import { useEffect, useState } from 'react';
import {
  Eye,
  EyeOff,
  Moon,
  Sun,
  Ticket,
} from 'lucide-react';
import { AppShell } from '../../components/ui/AppShell';
import { AvatarBadge } from '../../components/ui/AvatarBadge';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { FeedbackOverlay, type FeedbackKind } from '../../components/ui/FeedbackOverlay';
import { FloatingPillTabBar, type KosFlowTabId } from '../../components/ui/FloatingPillTabBar';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { kosFlowApi } from '../../lib/api';
import {
  clearAppBackgroundTimestamp,
  isPinEnabled,
  recordAppBackgrounded,
  shouldLockAfterBackground,
} from '../../lib/pinLock';
import type { GroupDTO, TransactionDTO } from '../../lib/types';
import { useAuthStore } from '../../stores/authStore';
import { FinanceProvider, useFinanceStore } from '../../stores/financeStore';
import { useThemeStore, type ThemePreference } from '../../stores/themeStore';
import {
  GroupExpenseSheet,
  type GroupExpenseScanDraft,
} from '../groups/GroupExpenseSheet';
import { GroupsTab } from '../groups/GroupsTab';
import { HomeTab } from '../home/HomeTab';
import {
  PlanningAnalyticsView,
  type PlanningSubTab,
} from '../planning/PlanningAnalyticsView';
import { PinLockOverlay } from '../profile/PinLockOverlay';
import { ProfileTab } from '../profile/ProfileTab';
import { ScanReceiptSheet } from '../scan/ScanReceiptSheet';
import { TransactionDetailSheet } from '../transactions/TransactionDetailSheet';
import {
  TransactionFormSheet,
  type PersonalTxType,
} from '../transactions/TransactionFormSheet';
import { WalletsTab } from '../wallets/WalletsTab';

const NEXT_THEME: Record<ThemePreference, ThemePreference> = {
  system: 'light',
  light: 'dark',
  dark: 'system',
};

const THEME_LABEL: Record<ThemePreference, string> = {
  system: 'Sistem',
  light: 'Terang',
  dark: 'Gelap',
};

interface FeedbackState {
  open: boolean;
  kind: FeedbackKind;
  title: string;
  message: string;
}

function AuthenticatedShell() {
  const {
    user,
    isRefreshingProfile,
    isOfflineFallback: isAuthOffline,
    profileError,
    pendingInviteCode,
    refreshMe,
    logout,
    clearPendingInviteCode,
  } = useAuthStore();
  const { isOfflineFallback: isFinanceOffline } = useFinanceStore();
  const {
    themePreference,
    resolvedTheme,
    isBalanceHidden,
    setThemePreference,
    toggleBalanceHidden,
  } = useThemeStore();

  const [activeTab, setActiveTab] = useState<KosFlowTabId>('home');
  const [planningSubTab, setPlanningSubTab] = useState<PlanningSubTab | null>(null);
  const [isPinLocked, setIsPinLocked] = useState<boolean>(() => isPinEnabled());

  // Shared modal sheet states
  const [txFormOpen, setTxFormOpen] = useState(false);
  const [txFormInitialType, setTxFormInitialType] = useState<PersonalTxType>('expense');
  const [txFormInitialWalletId, setTxFormInitialWalletId] = useState<string | undefined>(
    undefined
  );
  const [selectedTx, setSelectedTx] = useState<TransactionDTO | null>(null);
  const [scanSheetOpen, setScanSheetOpen] = useState(false);

  // Global Scan -> Group Expense conversion states
  const [globalGroupExpenseOpen, setGlobalGroupExpenseOpen] = useState(false);
  const [scanDraftForGroup, setScanDraftForGroup] = useState<GroupExpenseScanDraft | null>(
    null
  );
  const [availableGroups, setAvailableGroups] = useState<GroupDTO[]>([]);

  const [feedback, setFeedback] = useState<FeedbackState>({
    open: false,
    kind: 'success',
    title: '',
    message: '',
  });

  useEffect(() => {
    if (pendingInviteCode) {
      setActiveTab('groups');
      setPlanningSubTab(null);
    }
  }, [pendingInviteCode]);

  useEffect(() => {
    const handleVisibilityChange = () => {
      if (document.visibilityState === 'hidden') {
        recordAppBackgrounded();
      } else if (document.visibilityState === 'visible') {
        if (shouldLockAfterBackground()) {
          setIsPinLocked(true);
        }
        clearAppBackgroundTimestamp();
      }
    };

    document.addEventListener('visibilitychange', handleVisibilityChange);
    return () => {
      document.removeEventListener('visibilitychange', handleVisibilityChange);
    };
  }, []);

  const handleSelectTab = (tab: KosFlowTabId) => {
    setActiveTab(tab);
    setPlanningSubTab(null);
  };

  const showFeedback = (kind: FeedbackKind, title: string, message: string) => {
    setFeedback({ open: true, kind, title, message });
  };

  const openTransactionForm = (type: PersonalTxType, walletId?: string) => {
    setTxFormInitialType(type);
    setTxFormInitialWalletId(walletId);
    setTxFormOpen(true);
  };

  const handleConvertScanToGroupSplit = async (draft: GroupExpenseScanDraft) => {
    setScanDraftForGroup(draft);
    try {
      const groups = await kosFlowApi.getGroups();
      setAvailableGroups(groups);
    } catch {
      setAvailableGroups([]);
    }
    setGlobalGroupExpenseOpen(true);
  };

  const displayName = user?.name ?? 'Pengguna KosFlow';

  return (
    <AppShell hasTabBar isOfflineFallback={isAuthOffline || isFinanceOffline}>
      <header
        className="flex items-center justify-between px-5 pb-4"
        style={{ paddingTop: 'calc(16px + env(safe-area-inset-top))' }}
      >
        <button
          type="button"
          onClick={() => setActiveTab('profile')}
          aria-label="Buka profil akun"
          className="flex min-w-0 items-center gap-3 rounded-full py-1 pr-2 text-left transition-opacity hover:opacity-90"
        >
          <AvatarBadge name={displayName} avatarUrl={user?.avatarUrl} size={40} />
          <div className="min-w-0">
            <p className="text-[12px] font-medium text-[var(--kf-text-secondary)]">
              Halo, selamat datang
            </p>
            <p className="truncate text-[16px] font-bold text-[var(--kf-text-primary)]">
              {displayName}
            </p>
          </div>
        </button>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={toggleBalanceHidden}
            aria-label={isBalanceHidden ? 'Tampilkan nominal saldo' : 'Sembunyikan nominal saldo'}
            className="kf-card flex h-11 w-11 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            {isBalanceHidden ? (
              <EyeOff className="h-[18px] w-[18px]" aria-hidden="true" />
            ) : (
              <Eye className="h-[18px] w-[18px]" aria-hidden="true" />
            )}
          </button>

          <button
            type="button"
            onClick={() => setThemePreference(NEXT_THEME[themePreference])}
            aria-label={`Ubah tema tampilan (saat ini ${THEME_LABEL[themePreference]})`}
            className="kf-card flex h-11 w-11 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            {resolvedTheme === 'dark' ? (
              <Moon className="h-[18px] w-[18px]" aria-hidden="true" />
            ) : (
              <Sun className="h-[18px] w-[18px]" aria-hidden="true" />
            )}
          </button>
        </div>
      </header>

      <main className="space-y-4 px-5">
        {profileError && (
          <ErrorBanner message={profileError} onRetry={() => void refreshMe()} />
        )}

        {pendingInviteCode && activeTab !== 'groups' && (
          <div className="kf-card flex items-center justify-between gap-3 rounded-[20px] p-4">
            <div className="flex min-w-0 items-center gap-3">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
                <Ticket className="h-[18px] w-[18px]" aria-hidden="true" />
              </div>
              <div className="min-w-0">
                <p className="text-[13px] font-semibold text-[var(--kf-text-primary)]">
                  Undangan Grup: {pendingInviteCode}
                </p>
                <button
                  type="button"
                  onClick={() => setActiveTab('groups')}
                  className="text-[12px] font-semibold text-[var(--kf-accent-text)] hover:underline"
                >
                  Buka tab Grup Kos untuk bergabung
                </button>
              </div>
            </div>
            <button
              type="button"
              onClick={clearPendingInviteCode}
              className="min-h-[36px] shrink-0 rounded-xl px-2.5 text-[12px] font-semibold text-[var(--kf-text-secondary)] hover:underline"
            >
              Hapus
            </button>
          </div>
        )}

        {isRefreshingProfile && !user ? (
          <SkeletonCard height={180} label="Memuat profil pengguna dari server" />
        ) : (
          <>
            {activeTab === 'home' &&
              (planningSubTab ? (
                <PlanningAnalyticsView
                  key={planningSubTab}
                  initialSubTab={planningSubTab}
                  onBack={() => setPlanningSubTab(null)}
                  onShowFeedback={showFeedback}
                />
              ) : (
                <HomeTab
                  onOpenNewTransaction={(type) => openTransactionForm(type)}
                  onOpenScan={() => setScanSheetOpen(true)}
                  onSelectTransaction={(tx) => setSelectedTx(tx)}
                  onOpenPlanning={(subTab) => setPlanningSubTab(subTab)}
                />
              ))}

            {activeTab === 'wallets' && (
              <WalletsTab
                onQuickTransaction={(type, walletId) => openTransactionForm(type, walletId)}
                onSelectTransaction={(tx) => setSelectedTx(tx)}
                onShowFeedback={showFeedback}
              />
            )}

            {activeTab === 'groups' && (
              <GroupsTab onShowFeedback={showFeedback} />
            )}

            {activeTab === 'profile' && (
              <ProfileTab
                onOpenWallets={() => {
                  setPlanningSubTab(null);
                  setActiveTab('wallets');
                }}
                onShowFeedback={showFeedback}
              />
            )}
          </>
        )}
      </main>

      <FloatingPillTabBar
        activeTab={activeTab}
        onSelectTab={handleSelectTab}
        onScanTap={() => setScanSheetOpen(true)}
      />

      <TransactionFormSheet
        open={txFormOpen}
        initialType={txFormInitialType}
        initialWalletId={txFormInitialWalletId}
        onClose={() => setTxFormOpen(false)}
        onSuccess={(title, message) => showFeedback('success', title, message)}
      />

      <TransactionDetailSheet
        open={Boolean(selectedTx)}
        transaction={selectedTx}
        onClose={() => setSelectedTx(null)}
        onDeleted={(title, message) => showFeedback('success', title, message)}
      />

      <ScanReceiptSheet
        open={scanSheetOpen}
        onClose={() => setScanSheetOpen(false)}
        onSwitchToManual={() => openTransactionForm('expense')}
        onConvertToGroupSplit={(draft) => void handleConvertScanToGroupSplit(draft)}
        onSuccess={(title, message) => showFeedback('success', title, message)}
      />

      <GroupExpenseSheet
        open={globalGroupExpenseOpen}
        group={null}
        availableGroups={availableGroups}
        members={[]}
        initialScanDraft={scanDraftForGroup}
        onClose={() => {
          setGlobalGroupExpenseOpen(false);
          setScanDraftForGroup(null);
        }}
        onSaved={(title, message) => {
          setActiveTab('groups');
          showFeedback('success', title, message);
        }}
      />

      <FeedbackOverlay
        open={feedback.open}
        kind={feedback.kind}
        title={feedback.title}
        message={feedback.message}
        onClose={() => setFeedback((prev) => ({ ...prev, open: false }))}
      />

      <PinLockOverlay
        open={isPinLocked}
        userName={user?.name}
        onUnlock={() => setIsPinLocked(false)}
        onForceLogout={() => {
          setIsPinLocked(false);
          logout();
        }}
      />
    </AppShell>
  );
}

export function MainLayout() {
  return (
    <FinanceProvider>
      <AuthenticatedShell />
    </FinanceProvider>
  );
}
