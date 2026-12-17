import { useCallback, useEffect, useMemo, useState } from 'react';
import { ChevronRight, Plus, QrCode, Users } from 'lucide-react';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { getCachedJson, setCachedJson } from '../../lib/cache';
import { formatRupiah } from '../../lib/format';
import type { GroupBalancesResponse, GroupDTO } from '../../lib/types';
import { useAuthStore } from '../../stores/authStore';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { CreateGroupSheet } from './CreateGroupSheet';
import { GroupDetailView } from './GroupDetailView';
import { JoinGroupSheet } from './JoinGroupSheet';

const GROUPS_CACHE_KEY = 'groups_list_snapshot_v1';

interface GroupsListCache {
  groups: GroupDTO[];
  balancesByGroupId: Record<string, GroupBalancesResponse>;
}

interface GroupsTabProps {
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

export function GroupsTab({ onShowFeedback }: GroupsTabProps) {
  const { user, pendingInviteCode, clearPendingInviteCode } = useAuthStore();
  const { summary } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const cachedInitial = useMemo(
    () => getCachedJson<GroupsListCache>(GROUPS_CACHE_KEY),
    []
  );

  const [groups, setGroups] = useState<GroupDTO[]>(() => cachedInitial?.groups ?? []);
  const [balancesByGroupId, setBalancesByGroupId] = useState<
    Record<string, GroupBalancesResponse>
  >(() => cachedInitial?.balancesByGroupId ?? {});
  const [selectedGroup, setSelectedGroup] = useState<GroupDTO | null>(null);
  const [isLoading, setIsLoading] = useState(!cachedInitial);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const [createOpen, setCreateOpen] = useState(false);
  const [joinOpen, setJoinOpen] = useState(false);
  const [prefilledInviteCode, setPrefilledInviteCode] = useState<string | null>(null);

  const loadGroups = useCallback(async () => {
    setErrorMessage(null);
    try {
      const fetchedGroups = await kosFlowApi.getGroups();
      setGroups(fetchedGroups);

      const balancesEntries = await Promise.allSettled(
        fetchedGroups.map(async (g) => {
          const b = await kosFlowApi.getGroupBalances(g.id);
          return [g.id, b] as const;
        })
      );

      const nextBalances: Record<string, GroupBalancesResponse> = {};
      for (const entry of balancesEntries) {
        if (entry.status === 'fulfilled') {
          nextBalances[entry.value[0]] = entry.value[1];
        }
      }
      setBalancesByGroupId(nextBalances);
      setCachedJson<GroupsListCache>(GROUPS_CACHE_KEY, {
        groups: fetchedGroups,
        balancesByGroupId: nextBalances,
      });
    } catch (err) {
      if (!(err instanceof ApiClientError && err.isLikelyOffline && groups.length > 0)) {
        setErrorMessage(
          err instanceof ApiClientError ? err.message : 'Gagal memuat daftar grup kos.'
        );
      }
    } finally {
      setIsLoading(false);
    }
  }, [groups.length]);

  useEffect(() => {
    void loadGroups();
  }, [loadGroups]);

  // Auto-handle pendingInviteCode captured from /join?code=...
  useEffect(() => {
    if (!pendingInviteCode) return;
    setSelectedGroup(null);
    setPrefilledInviteCode(pendingInviteCode);
    setJoinOpen(true);
  }, [pendingInviteCode]);

  const { totalReceivableIdr, totalPayableIdr } = useMemo(() => {
    if (Object.keys(balancesByGroupId).length === 0 && summary) {
      return {
        totalReceivableIdr: summary.totalReceivableIdr,
        totalPayableIdr: summary.totalPayableIdr,
      };
    }

    let receivable = 0;
    let payable = 0;
    for (const g of groups) {
      const bal = balancesByGroupId[g.id];
      const myEntry = bal?.memberBalances.find(
        (m) => m.isActive && m.userId === user?.id
      );
      if (myEntry) {
        if (myEntry.netBalanceIdr > 0) receivable += myEntry.netBalanceIdr;
        else if (myEntry.netBalanceIdr < 0) payable += -myEntry.netBalanceIdr;
      }
    }
    return { totalReceivableIdr: receivable, totalPayableIdr: payable };
  }, [balancesByGroupId, groups, summary, user?.id]);

  if (selectedGroup) {
    return (
      <GroupDetailView
        group={selectedGroup}
        onBack={() => {
          setSelectedGroup(null);
          void loadGroups();
        }}
        onGroupRemoved={(title, message) => {
          setSelectedGroup(null);
          void loadGroups();
          onShowFeedback('success', title, message);
        }}
        onShowFeedback={onShowFeedback}
      />
    );
  }

  return (
    <section aria-label="Tab Grup Kos" className="space-y-5">
      {/* Header & Top Action Buttons */}
      <div className="flex items-center justify-between gap-2.5">
        <div>
          <h1 className="text-[22px] font-bold text-[var(--kf-text-primary)]">Grup Kos</h1>
          <p className="text-[12.5px] text-[var(--kf-text-secondary)]">
            {groups.length} grup aktif
          </p>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() => {
              setPrefilledInviteCode(null);
              setJoinOpen(true);
            }}
            className="kf-card flex min-h-[42px] items-center gap-1.5 rounded-full px-3.5 text-[13px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <QrCode className="h-4 w-4" aria-hidden="true" />
            <span>Gabung</span>
          </button>

          <button
            type="button"
            onClick={() => setCreateOpen(true)}
            className="flex min-h-[42px] items-center gap-1.5 rounded-full bg-[#006BE6] px-3.5 text-[13px] font-semibold text-white shadow-[0_6px_14px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#005EC9] active:scale-95"
          >
            <Plus className="h-4 w-4" strokeWidth={2.4} aria-hidden="true" />
            <span>Buat Grup</span>
          </button>
        </div>
      </div>

      {/* Global Position Summary */}
      <div className="grid grid-cols-2 gap-3">
        <div className="kf-card rounded-[22px] p-4">
          <p className="text-[12px] font-medium text-[var(--kf-text-secondary)]">
            Total Piutang
          </p>
          <p className="kf-tabular mt-1 text-[20px] font-bold text-[var(--kf-success-text)]">
            {formatRupiah(totalReceivableIdr, { hidden: isBalanceHidden })}
          </p>
        </div>

        <div className="kf-card rounded-[22px] p-4">
          <p className="text-[12px] font-medium text-[var(--kf-text-secondary)]">
            Total Utang
          </p>
          <p className="kf-tabular mt-1 text-[20px] font-bold text-[var(--kf-danger-text)]">
            {formatRupiah(totalPayableIdr, { hidden: isBalanceHidden })}
          </p>
        </div>
      </div>

      {errorMessage && (
        <ErrorBanner message={errorMessage} onRetry={() => void loadGroups()} />
      )}

      {/* Groups List */}
      {isLoading && groups.length === 0 ? (
        <div className="space-y-3">
          <SkeletonCard height={116} label="Memuat grup kos" />
          <SkeletonCard height={116} label="Memuat grup kos" />
        </div>
      ) : groups.length === 0 ? (
        <EmptyStateCard
          icon={Users}
          title="Belum ada grup kos"
          message="Buat grup baru untuk kamar kos Anda atau gabung menggunakan kode/QR undangan."
          actionLabel="Buat Grup Pertama"
          onAction={() => setCreateOpen(true)}
        />
      ) : (
        <div className="space-y-3">
          {groups.map((group) => {
            const bal = balancesByGroupId[group.id];
            const activeCount = bal?.memberBalances.filter((m) => m.isActive).length ?? 0;
            const myNet =
              bal?.memberBalances.find((m) => m.isActive && m.userId === user?.id)
                ?.netBalanceIdr ?? 0;

            const statusText = isBalanceHidden
              ? 'Rp ••••••'
              : myNet > 0
                ? `Piutang +${formatRupiah(myNet)}`
                : myNet < 0
                  ? `Utang -${formatRupiah(Math.abs(myNet))}`
                  : 'Lunas Rp0';

            const statusBadgeClass =
              myNet > 0
                ? 'bg-[#10B981]/14 text-[var(--kf-success-text)]'
                : myNet < 0
                  ? 'bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]'
                  : 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]';

            return (
              <button
                key={group.id}
                type="button"
                onClick={() => setSelectedGroup(group)}
                className="kf-card flex w-full items-center justify-between gap-3 rounded-[24px] p-4 text-left transition-transform active:scale-[0.99]"
              >
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2">
                    <h2 className="truncate text-[16px] font-bold text-[var(--kf-text-primary)]">
                      {group.name}
                    </h2>
                    <span className="shrink-0 rounded-full bg-[var(--kf-bg-inset)] px-2 py-0.5 font-mono text-[10.5px] font-bold text-[var(--kf-text-secondary)]">
                      {group.inviteCode}
                    </span>
                  </div>

                  {group.description && (
                    <p className="mt-0.5 truncate text-[12.5px] text-[var(--kf-text-secondary)]">
                      {group.description}
                    </p>
                  )}

                  <div className="mt-2.5 flex flex-wrap items-center gap-2">
                    <span
                      className={`kf-tabular rounded-full px-2.5 py-0.5 text-[11.5px] font-semibold ${statusBadgeClass}`}
                    >
                      {statusText}
                    </span>
                    {activeCount > 0 && (
                      <span className="text-[12px] text-[var(--kf-text-secondary)]">
                        {activeCount} anggota
                      </span>
                    )}
                  </div>
                </div>

                <ChevronRight
                  className="h-5 w-5 shrink-0 text-[var(--kf-text-tertiary)]"
                  aria-hidden="true"
                />
              </button>
            );
          })}
        </div>
      )}

      <CreateGroupSheet
        open={createOpen}
        defaultDisplayName={user?.name ?? ''}
        onClose={() => setCreateOpen(false)}
        onCreated={(group) => {
          void loadGroups();
          setSelectedGroup(group);
          onShowFeedback(
            'success',
            'Grup Berhasil Dibuat',
            `Bagikan kode ${group.inviteCode} agar teman kos bisa bergabung.`
          );
        }}
      />

      <JoinGroupSheet
        open={joinOpen}
        initialCode={prefilledInviteCode}
        defaultDisplayName={user?.name ?? ''}
        onClose={() => {
          setJoinOpen(false);
          setPrefilledInviteCode(null);
          if (pendingInviteCode) {
            clearPendingInviteCode();
          }
        }}
        onJoined={(group) => {
          setPrefilledInviteCode(null);
          if (pendingInviteCode) {
            clearPendingInviteCode();
          }
          void loadGroups();
          setSelectedGroup(group);
          onShowFeedback(
            'success',
            'Berhasil Bergabung',
            `Anda kini tergabung di grup ${group.name}.`
          );
        }}
      />
    </section>
  );
}
