import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ArrowRight,
  Check,
  ChevronLeft,
  Copy,
  HandCoins,
  LogOut,
  MessageCircle,
  MoreHorizontal,
  Plus,
  QrCode,
  Receipt,
  Settings2,
  Trash2,
  UserPlus,
  Users,
} from 'lucide-react';
import { AvatarBadge } from '../../components/ui/AvatarBadge';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { getCachedJson, setCachedJson } from '../../lib/cache';
import { formatRupiah, formatShortDateId } from '../../lib/format';
import type {
  GroupBalancesResponse,
  GroupDTO,
  GroupMemberManagementItemDTO,
  GroupSettlementItemDTO,
  SimplifiedDebtDTO,
  TransactionDTO,
  TransactionDetailResponse,
} from '../../lib/types';
import { useAuthStore } from '../../stores/authStore';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { AddGuestSheet } from './AddGuestSheet';
import { GroupExpenseSheet } from './GroupExpenseSheet';
import { GroupQrInviteSheet } from './GroupQrInviteSheet';
import { GroupSplitDetailSheet } from './GroupSplitDetailSheet';
import { ManageMembersSheet } from './ManageMembersSheet';
import { SettlementSheet } from './SettlementSheet';

interface GroupDetailCache {
  balances: GroupBalancesResponse;
  settlements: GroupSettlementItemDTO[];
  transactions: TransactionDTO[];
}

interface GroupDetailViewProps {
  group: GroupDTO;
  onBack: () => void;
  onGroupRemoved: (title: string, message: string) => void;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

export function GroupDetailView({
  group,
  onBack,
  onGroupRemoved,
  onShowFeedback,
}: GroupDetailViewProps) {
  const { user } = useAuthStore();
  const { refreshAll } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const cacheKey = `group_detail_${group.id}`;
  const cachedInitial = useMemo(
    () => getCachedJson<GroupDetailCache>(cacheKey),
    [cacheKey]
  );

  const [balances, setBalances] = useState<GroupBalancesResponse | null>(
    () => cachedInitial?.balances ?? null
  );
  const [settlements, setSettlements] = useState<GroupSettlementItemDTO[]>(
    () => cachedInitial?.settlements ?? []
  );
  const [groupTransactions, setGroupTransactions] = useState<TransactionDTO[]>(
    () => cachedInitial?.transactions ?? []
  );
  const [txDetailsById, setTxDetailsById] = useState<Record<string, TransactionDetailResponse>>({});
  const [managedMembers, setManagedMembers] = useState<GroupMemberManagementItemDTO[]>([]);
  const [isLoading, setIsLoading] = useState(!cachedInitial);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  // Sheet & menu states
  const [copiedCode, setCopiedCode] = useState(false);
  const [copiedWaText, setCopiedWaText] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const [qrSheetOpen, setQrSheetOpen] = useState(false);
  const [guestSheetOpen, setGuestSheetOpen] = useState(false);
  const [manageMembersOpen, setManageMembersOpen] = useState(false);
  const [expenseSheetOpen, setExpenseSheetOpen] = useState(false);
  const [editingDetail, setEditingDetail] = useState<TransactionDetailResponse | null>(null);
  const [selectedSplitTx, setSelectedSplitTx] = useState<TransactionDTO | null>(null);
  const [settlementSheetOpen, setSettlementSheetOpen] = useState(false);
  const [prefilledDebt, setPrefilledDebt] = useState<SimplifiedDebtDTO | null>(null);

  // Pending settlement confirm/reject states
  const [confirmingId, setConfirmingId] = useState<string | null>(null);
  const [rejectTarget, setRejectTarget] = useState<GroupSettlementItemDTO | null>(null);
  const [rejectReason, setRejectReason] = useState('');
  const [rejectError, setRejectError] = useState<string | null>(null);
  const [isRejecting, setIsRejecting] = useState(false);

  // Leave / Delete Group confirmation
  const [leaveConfirmOpen, setLeaveConfirmOpen] = useState(false);
  const [deleteConfirmOpen, setDeleteConfirmOpen] = useState(false);
  const [isGroupMutating, setIsGroupMutating] = useState(false);

  const loadGroupDetail = useCallback(async () => {
    setErrorMessage(null);
    try {
      const [fetchedBalances, fetchedSettlements, fetchedTxs] = await Promise.all([
        kosFlowApi.getGroupBalances(group.id),
        kosFlowApi.getGroupSettlements(group.id),
        kosFlowApi.getTransactions({ groupId: group.id, limit: 30 }),
      ]);

      setBalances(fetchedBalances);
      setSettlements(fetchedSettlements);
      setGroupTransactions(fetchedTxs);

      setCachedJson<GroupDetailCache>(cacheKey, {
        balances: fetchedBalances,
        settlements: fetchedSettlements,
        transactions: fetchedTxs,
      });

      // Optionally check admin membership list silently
      kosFlowApi
        .getGroupMembersManagement(group.id)
        .then((res) => setManagedMembers(res.members))
        .catch(() => setManagedMembers([]));

      // Hydrate recent split details for item/participant badges
      const topTxs = fetchedTxs.slice(0, 10);
      if (topTxs.length > 0) {
        const results = await Promise.allSettled(
          topTxs.map((tx) => kosFlowApi.getTransactionDetail(tx.id))
        );
        const map: Record<string, TransactionDetailResponse> = {};
        results.forEach((res) => {
          if (res.status === 'fulfilled') {
            map[res.value.transaction.id] = res.value;
          }
        });
        setTxDetailsById((prev) => ({ ...prev, ...map }));
      }
    } catch (err) {
      if (!(err instanceof ApiClientError && err.isLikelyOffline && balances)) {
        setErrorMessage(
          err instanceof ApiClientError ? err.message : 'Gagal memuat detail grup.'
        );
      }
    } finally {
      setIsLoading(false);
    }
  }, [group.id, cacheKey]);

  useEffect(() => {
    void loadGroupDetail();
  }, [loadGroupDetail]);

  const activeMembers = useMemo(
    () => (balances?.memberBalances ?? []).filter((m) => m.isActive),
    [balances]
  );

  const myBalance = useMemo(
    () => activeMembers.find((m) => m.userId === user?.id) ?? null,
    [activeMembers, user?.id]
  );

  const myMemberId = myBalance?.memberId ?? null;
  const myNetBalanceIdr = myBalance?.netBalanceIdr ?? 0;

  const isCurrentUserAdmin = useMemo(() => {
    if (!user?.id) return false;
    if (group.createdByUserId === user.id) return true;
    return managedMembers.some(
      (m) => m.userId === user.id && m.isActive && m.role === 'admin'
    );
  }, [user?.id, group.createdByUserId, managedMembers]);

  const totalGroupSplitIdr = useMemo(
    () => groupTransactions.reduce((sum, tx) => sum + tx.totalAmountIdr, 0),
    [groupTransactions]
  );

  const pendingSettlements = useMemo(
    () => settlements.filter((s) => s.settlement.status === 'pending'),
    [settlements]
  );

  const processedSettlements = useMemo(
    () => settlements.filter((s) => s.settlement.status !== 'pending'),
    [settlements]
  );

  const simplifiedDebts = balances?.simplifiedDebts ?? [];
  const canDeleteGroup = useMemo(
    () =>
      activeMembers.every((m) => m.netBalanceIdr === 0) &&
      pendingSettlements.length === 0,
    [activeMembers, pendingSettlements.length]
  );

  const handleCopyInviteCode = async () => {
    try {
      await navigator.clipboard.writeText(group.inviteCode);
      setCopiedCode(true);
      window.setTimeout(() => setCopiedCode(false), 1800);
    } catch {
      onShowFeedback('error', 'Gagal Menyalin', 'Tidak dapat mengakses clipboard browser.');
    }
  };

  const buildWhatsAppSummaryText = () => {
    const lines: string[] = [
      `Ringkasan Tagihan Patungan: ${group.name}`,
      `Kode Grup: ${group.inviteCode}`,
      '',
      'Posisi Saldo Anggota:',
    ];

    for (const member of activeMembers) {
      const statusText =
        member.netBalanceIdr > 0
          ? `Piutang +${formatRupiah(member.netBalanceIdr)}`
          : member.netBalanceIdr < 0
            ? `Utang -${formatRupiah(Math.abs(member.netBalanceIdr))}`
            : 'Lunas Rp0';
      lines.push(`- ${member.displayName}: ${statusText}`);
    }

    lines.push('');
    if (simplifiedDebts.length === 0) {
      lines.push('Semua utang patungan sudah lunas.');
    } else {
      lines.push('Daftar Saran Transfer:');
      for (const debt of simplifiedDebts) {
        lines.push(
          `- ${debt.fromDisplayName} -> ${debt.toDisplayName}: ${formatRupiah(debt.amountIdr)}`
        );
      }
    }

    if (user?.paymentAccountInfo) {
      lines.push('', `Rekening Tujuan (${user.name}): ${user.paymentAccountInfo}`);
    }

    return lines.join('\n');
  };

  const handleCopyWaText = async () => {
    try {
      await navigator.clipboard.writeText(buildWhatsAppSummaryText());
      setCopiedWaText(true);
      window.setTimeout(() => setCopiedWaText(false), 1800);
    } catch {
      onShowFeedback('error', 'Gagal Menyalin', 'Tidak dapat menyalin teks tagihan.');
    }
  };

  const handleConfirmPending = async (item: GroupSettlementItemDTO) => {
    setConfirmingId(item.settlement.id);
    try {
      await kosFlowApi.confirmSettlement(item.settlement.id);
      await Promise.all([loadGroupDetail(), refreshAll({ silent: true })]);
      onShowFeedback(
        'success',
        'Pelunasan Dikonfirmasi',
        `Pembayaran ${formatRupiah(item.settlement.amountIdr)} dari ${item.fromDisplayName} telah lunas.`
      );
    } catch (err) {
      onShowFeedback(
        'error',
        'Gagal Mengonfirmasi',
        err instanceof ApiClientError ? err.message : 'Silakan coba lagi.'
      );
    } finally {
      setConfirmingId(null);
    }
  };

  const handleSubmitReject = async () => {
    if (!rejectTarget) return;
    if (rejectReason.trim().length < 3) {
      setRejectError('Alasan penolakan minimal 3 karakter.');
      return;
    }

    setRejectError(null);
    setIsRejecting(true);
    try {
      await kosFlowApi.rejectSettlement(rejectTarget.settlement.id, rejectReason.trim());
      setRejectTarget(null);
      setRejectReason('');
      await loadGroupDetail();
      onShowFeedback(
        'success',
        'Pelunasan Ditolak',
        `Pengajuan dari ${rejectTarget.fromDisplayName} telah ditolak.`
      );
    } catch (err) {
      setRejectError(
        err instanceof ApiClientError ? err.message : 'Gagal menolak pelunasan.'
      );
    } finally {
      setIsRejecting(false);
    }
  };

  const handleLeaveGroup = async () => {
    setIsGroupMutating(true);
    try {
      await kosFlowApi.leaveGroup(group.id);
      setLeaveConfirmOpen(false);
      await refreshAll({ silent: true });
      onGroupRemoved('Keluar dari Grup', `Anda berhasil keluar dari grup ${group.name}.`);
    } catch (err) {
      setLeaveConfirmOpen(false);
      onShowFeedback(
        'error',
        'Belum Bisa Keluar',
        err instanceof ApiClientError
          ? err.message
          : 'Pastikan saldo Anda di grup tepat Rp0 sebelum keluar.'
      );
    } finally {
      setIsGroupMutating(false);
    }
  };

  const handleDeleteGroup = async () => {
    setIsGroupMutating(true);
    try {
      await kosFlowApi.deleteGroup(group.id);
      setDeleteConfirmOpen(false);
      await refreshAll({ silent: true });
      onGroupRemoved('Grup Dihapus', `Grup ${group.name} berhasil dihapus permanen.`);
    } catch (err) {
      setDeleteConfirmOpen(false);
      onShowFeedback(
        'error',
        'Gagal Menghapus Grup',
        err instanceof ApiClientError ? err.message : 'Pastikan seluruh saldo grup sudah Rp0.'
      );
    } finally {
      setIsGroupMutating(false);
    }
  };

  return (
    <section aria-label={`Detail grup ${group.name}`} className="space-y-4">
      {/* Header */}
      <div className="flex items-start justify-between gap-2.5">
        <div className="flex min-w-0 items-start gap-2.5">
          <button
            type="button"
            onClick={onBack}
            aria-label="Kembali ke daftar grup"
            className="kf-card flex h-11 w-11 shrink-0 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <ChevronLeft className="h-5 w-5" aria-hidden="true" />
          </button>

          <div className="min-w-0 pt-0.5">
            <h1 className="truncate text-[20px] font-bold leading-snug text-[var(--kf-text-primary)]">
              {group.name}
            </h1>
            <div className="mt-1 flex flex-wrap items-center gap-2">
              <span className="text-[12px] font-medium text-[var(--kf-text-secondary)]">
                {activeMembers.length} anggota aktif
              </span>
              <button
                type="button"
                onClick={() => void handleCopyInviteCode()}
                aria-label={`Salin kode undangan ${group.inviteCode}`}
                className="inline-flex min-h-[28px] items-center gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] px-2.5 font-mono text-[11.5px] font-bold text-[var(--kf-text-primary)]"
              >
                <span>{group.inviteCode}</span>
                {copiedCode ? (
                  <Check className="h-3 w-3 text-[var(--kf-success-text)]" aria-hidden="true" />
                ) : (
                  <Copy className="h-3 w-3 text-[var(--kf-text-secondary)]" aria-hidden="true" />
                )}
              </button>
            </div>
            {group.description && (
              <p className="mt-1 text-[12.5px] text-[var(--kf-text-secondary)]">
                {group.description}
              </p>
            )}
          </div>
        </div>

        <div className="flex shrink-0 items-center gap-1.5">
          <button
            type="button"
            onClick={() => setQrSheetOpen(true)}
            aria-label="Tampilkan QR undangan grup"
            className="kf-card flex h-11 w-11 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <QrCode className="h-[18px] w-[18px]" aria-hidden="true" />
          </button>

          <button
            type="button"
            onClick={() => setMenuOpen(true)}
            aria-label="Menu pengaturan grup"
            className="kf-card flex h-11 w-11 items-center justify-center rounded-full text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <MoreHorizontal className="h-[18px] w-[18px]" aria-hidden="true" />
          </button>
        </div>
      </div>

      {errorMessage && (
        <ErrorBanner message={errorMessage} onRetry={() => void loadGroupDetail()} />
      )}

      {isLoading && !balances ? (
        <div className="space-y-4">
          <SkeletonCard height={160} label="Memuat posisi saldo grup" />
          <SkeletonCard height={120} label="Memuat ringkasan transfer grup" />
        </div>
      ) : (
        <>
          {/* Kartu Posisi Kamu di Grup */}
          <div className="kf-card rounded-[26px] p-5">
            <div className="flex items-start justify-between gap-3">
              <div>
                <p className="text-[13px] font-medium text-[var(--kf-text-secondary)]">
                  Posisi Kamu di Grup
                </p>
                <p
                  className={`kf-tabular mt-1 text-[30px] font-bold leading-tight ${
                    myNetBalanceIdr > 0
                      ? 'text-[var(--kf-success-text)]'
                      : myNetBalanceIdr < 0
                        ? 'text-[var(--kf-danger-text)]'
                        : 'text-[var(--kf-text-primary)]'
                  }`}
                >
                  {isBalanceHidden
                    ? 'Rp ••••••'
                    : myNetBalanceIdr > 0
                      ? `+${formatRupiah(myNetBalanceIdr)}`
                      : formatRupiah(myNetBalanceIdr)}
                </p>
              </div>

              <span
                className={`rounded-full px-3 py-1 text-[11.5px] font-semibold ${
                  myNetBalanceIdr > 0
                    ? 'bg-[#10B981]/14 text-[var(--kf-success-text)]'
                    : myNetBalanceIdr < 0
                      ? 'bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]'
                      : 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]'
                }`}
              >
                {myNetBalanceIdr > 0 ? 'Piutang' : myNetBalanceIdr < 0 ? 'Utang' : 'Lunas'}
              </span>
            </div>

            <div className="mt-4 grid grid-cols-2 gap-3">
              <div className="kf-inset rounded-2xl p-3">
                <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">
                  Total Patungan Grup
                </p>
                <p className="kf-tabular mt-1 text-[16px] font-bold text-[var(--kf-text-primary)]">
                  {formatRupiah(totalGroupSplitIdr, { hidden: isBalanceHidden })}
                </p>
              </div>

              <div className="kf-inset rounded-2xl p-3">
                <p className="text-[11.5px] font-medium text-[var(--kf-text-secondary)]">
                  Anggota Aktif
                </p>
                <p className="kf-tabular mt-1 text-[16px] font-bold text-[var(--kf-text-primary)]">
                  {activeMembers.length} orang
                </p>
              </div>
            </div>
          </div>

          {/* 3 Tombol Aksi Cepat */}
          <div className="grid grid-cols-3 gap-2.5" role="group" aria-label="Aksi cepat grup">
            <button
              type="button"
              onClick={() => {
                setEditingDetail(null);
                setExpenseSheetOpen(true);
              }}
              className="kf-card flex min-h-[68px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-2 py-2.5 transition-transform active:scale-95"
            >
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#0A84FF]/14 text-[var(--kf-accent-text)]">
                <Plus className="h-4 w-4" strokeWidth={2.4} aria-hidden="true" />
              </span>
              <span className="text-[12px] font-semibold text-[var(--kf-text-primary)]">
                + Patungan
              </span>
            </button>

            <button
              type="button"
              onClick={() => {
                setPrefilledDebt(null);
                setSettlementSheetOpen(true);
              }}
              className="kf-card flex min-h-[68px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-2 py-2.5 transition-transform active:scale-95"
            >
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[#10B981]/14 text-[var(--kf-success-text)]">
                <HandCoins className="h-4 w-4" strokeWidth={2.2} aria-hidden="true" />
              </span>
              <span className="text-[12px] font-semibold text-[var(--kf-text-primary)]">
                Pelunasan
              </span>
            </button>

            <button
              type="button"
              onClick={() => setGuestSheetOpen(true)}
              className="kf-card flex min-h-[68px] flex-col items-center justify-center gap-1.5 rounded-[18px] px-2 py-2.5 transition-transform active:scale-95"
            >
              <span className="flex h-8 w-8 items-center justify-center rounded-full bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)]">
                <UserPlus className="h-4 w-4" strokeWidth={2.1} aria-hidden="true" />
              </span>
              <span className="text-[12px] font-semibold text-[var(--kf-text-primary)]">
                + Guest
              </span>
            </button>
          </div>

          {/* Pending Settlements Confirmation Card */}
          {pendingSettlements.length > 0 && (
            <div className="space-y-2.5">
              <h2 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
                Menunggu Konfirmasi ({pendingSettlements.length})
              </h2>
              {pendingSettlements.map((item) => {
                const isCreditor = item.viewerRole === 'creditor';
                const isConfirming = confirmingId === item.settlement.id;
                return (
                  <div
                    key={item.settlement.id}
                    className="kf-card space-y-3 rounded-[22px] border border-[#F59E0B]/35 p-4"
                  >
                    <div className="flex items-start justify-between gap-3">
                      <div className="min-w-0">
                        <p className="text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
                          {item.fromDisplayName} ke {item.toDisplayName}
                        </p>
                        <p className="mt-0.5 text-[12.5px] text-[var(--kf-warning-text)]">
                          {isCreditor
                            ? 'Menunggu konfirmasi Anda sebagai penerima'
                            : `Menunggu konfirmasi dari ${item.toDisplayName}`}
                        </p>
                      </div>
                      <span className="kf-tabular shrink-0 text-[16px] font-bold text-[var(--kf-text-primary)]">
                        {formatRupiah(item.settlement.amountIdr, { hidden: isBalanceHidden })}
                      </span>
                    </div>

                    {isCreditor && (
                      <div className="flex gap-2">
                        <button
                          type="button"
                          disabled={isConfirming}
                          onClick={() => void handleConfirmPending(item)}
                          className="flex min-h-[42px] flex-1 items-center justify-center rounded-xl bg-[#006BE6] px-3 text-[13.5px] font-semibold text-white hover:bg-[#005EC9] disabled:opacity-60"
                        >
                          {isConfirming ? 'Mengonfirmasi...' : 'Konfirmasi'}
                        </button>
                        <button
                          type="button"
                          disabled={isConfirming}
                          onClick={() => {
                            setRejectTarget(item);
                            setRejectReason('');
                            setRejectError(null);
                          }}
                          className="flex min-h-[42px] flex-1 items-center justify-center rounded-xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] px-3 text-[13.5px] font-semibold text-[var(--kf-danger-text)]"
                        >
                          Tolak
                        </button>
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          )}

          {/* Ringkasan Transfer (Debt Simplification) */}
          <div className="kf-card space-y-3 rounded-[24px] p-4">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
                Ringkasan Transfer
              </h2>
              <span className="text-[12px] text-[var(--kf-text-secondary)]">
                Paling ringkas
              </span>
            </div>

            {simplifiedDebts.length === 0 ? (
              <p className="rounded-2xl bg-[var(--kf-bg-inset)] p-3.5 text-[13px] font-medium text-[var(--kf-success-text)]">
                Semua saldo anggota sudah lunas (Rp0).
              </p>
            ) : (
              <div className="space-y-2">
                {simplifiedDebts.map((debt, idx) => (
                  <div
                    key={`${debt.fromMemberId}-${debt.toMemberId}-${idx}`}
                    className="kf-inset flex items-center justify-between gap-3 rounded-2xl px-3.5 py-3"
                  >
                    <div className="min-w-0 flex-1">
                      <p className="flex flex-wrap items-center gap-1.5 text-[13.5px] font-semibold text-[var(--kf-text-primary)]">
                        <span>{debt.fromDisplayName}</span>
                        <ArrowRight className="h-3.5 w-3.5 text-[var(--kf-text-secondary)]" aria-hidden="true" />
                        <span>{debt.toDisplayName}</span>
                      </p>
                      <p className="kf-tabular mt-0.5 text-[15px] font-bold text-[var(--kf-text-primary)]">
                        {formatRupiah(debt.amountIdr, { hidden: isBalanceHidden })}
                      </p>
                    </div>

                    <button
                      type="button"
                      onClick={() => {
                        setPrefilledDebt(debt);
                        setSettlementSheetOpen(true);
                      }}
                      className="min-h-[40px] shrink-0 rounded-xl bg-[#006BE6] px-3 text-[12.5px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-95"
                    >
                      {debt.toMemberId === myMemberId ? 'Tandai Lunas' : 'Bayar'}
                    </button>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Riwayat Patungan & Pelunasan */}
          <div className="space-y-3">
            <h2 className="text-[18px] font-semibold text-[var(--kf-text-primary)]">
              Riwayat Patungan
            </h2>

            {groupTransactions.length === 0 ? (
              <EmptyStateCard
                icon={Receipt}
                title="Belum ada patungan"
                message="Catat pengeluaran bersama atau pindai struk untuk membagi tagihan grup."
                actionLabel="Catat Patungan"
                onAction={() => {
                  setEditingDetail(null);
                  setExpenseSheetOpen(true);
                }}
              />
            ) : (
              <div className="space-y-2.5">
                {groupTransactions.map((tx) => {
                  const detail = txDetailsById[tx.id];
                  const hasSpecialItem =
                    detail?.items.some((it) => Boolean(it.assignedMemberId)) ?? false;
                  const participantCount = detail?.splits.length ?? 0;
                  const mySplit = detail?.splits.find((s) => s.debtorMemberId === myMemberId);

                  return (
                    <button
                      key={tx.id}
                      type="button"
                      onClick={() => setSelectedSplitTx(tx)}
                      className="kf-card block w-full overflow-hidden rounded-[22px] text-left transition-transform active:scale-[0.99]"
                    >
                      <div className="flex items-start justify-between gap-3 p-4">
                        <div className="min-w-0 flex-1">
                          <p className="truncate text-[15px] font-semibold text-[var(--kf-text-primary)]">
                            {tx.note?.trim() || detail?.category?.name || 'Patungan Kos'}
                          </p>
                          <p className="mt-0.5 text-[12.5px] text-[var(--kf-text-secondary)]">
                            Ditalangi {detail?.payer.displayName ?? 'Anggota'} •{' '}
                            {formatShortDateId(tx.occurredAt)}
                          </p>
                        </div>

                        <div className="shrink-0 text-right">
                          <p className="kf-tabular text-[15px] font-bold text-[var(--kf-text-primary)]">
                            {formatRupiah(tx.totalAmountIdr, { hidden: isBalanceHidden })}
                          </p>
                          {mySplit && (
                            <p className="kf-tabular mt-0.5 text-[11.5px] font-medium text-[var(--kf-text-secondary)]">
                              Porsi kamu: {formatRupiah(mySplit.owedAmountIdr, { hidden: isBalanceHidden })}
                            </p>
                          )}
                        </div>
                      </div>

                      <div className="flex items-center justify-between gap-2 border-t border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-4 py-2 text-[11.5px] font-medium">
                        <span className="text-[var(--kf-text-secondary)]">
                          {participantCount > 0 ? `${participantCount} peserta` : 'Lihat detail'}
                        </span>
                        {hasSpecialItem ? (
                          <span className="font-semibold text-[var(--kf-accent-text)]">
                            Item Khusus
                          </span>
                        ) : (
                          <span className="text-[var(--kf-text-secondary)]">Bagi Rata</span>
                        )}
                      </div>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          {/* Processed Settlements History */}
          {processedSettlements.length > 0 && (
            <div className="space-y-2.5">
              <h2 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
                Riwayat Pelunasan
              </h2>
              <div className="kf-card divide-y divide-[var(--kf-border-subtle)] rounded-[22px]">
                {processedSettlements.slice(0, 8).map((item) => {
                  const confirmed = item.settlement.status === 'confirmed';
                  return (
                    <div
                      key={item.settlement.id}
                      className="flex items-center justify-between gap-3 px-4 py-3"
                    >
                      <div className="min-w-0">
                        <p className="truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                          {item.fromDisplayName} ke {item.toDisplayName}
                        </p>
                        <p className="text-[12px] text-[var(--kf-text-secondary)]">
                          {formatShortDateId(item.settlement.createdAt)}
                        </p>
                      </div>
                      <div className="shrink-0 text-right">
                        <p className="kf-tabular text-[14px] font-bold text-[var(--kf-text-primary)]">
                          {formatRupiah(item.settlement.amountIdr, { hidden: isBalanceHidden })}
                        </p>
                        <p
                          className={`text-[11.5px] font-semibold ${
                            confirmed
                              ? 'text-[var(--kf-accent-text)]'
                              : 'text-[var(--kf-danger-text)]'
                          }`}
                        >
                          {confirmed ? 'Lunas' : 'Ditolak'}
                        </p>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* Kartu Saldo Anggota */}
          <div className="kf-card space-y-3 rounded-[24px] p-4">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-[16px] font-semibold text-[var(--kf-text-primary)]">
                Saldo Anggota ({activeMembers.length})
              </h2>
              {isCurrentUserAdmin && (
                <button
                  type="button"
                  onClick={() => setManageMembersOpen(true)}
                  className="inline-flex min-h-[36px] items-center gap-1 rounded-xl px-2.5 text-[12.5px] font-semibold text-[var(--kf-accent-text)] hover:bg-[#0A84FF]/10"
                >
                  <Settings2 className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>Kelola</span>
                </button>
              )}
            </div>

            <div className="divide-y divide-[var(--kf-border-subtle)]">
              {activeMembers.map((member) => {
                const isAdmin =
                  member.userId === group.createdByUserId ||
                  managedMembers.some(
                    (m) => m.memberId === member.memberId && m.role === 'admin'
                  );
                return (
                  <div
                    key={member.memberId}
                    className="flex items-center justify-between gap-3 py-2.5 first:pt-1 last:pb-1"
                  >
                    <div className="flex min-w-0 items-center gap-3">
                      <AvatarBadge
                        name={member.displayName}
                        avatarUrl={member.avatarUrl}
                        size={36}
                      />
                      <div className="flex min-w-0 flex-wrap items-center gap-1.5">
                        <span className="truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                          {member.displayName}
                        </span>
                        {isAdmin && (
                          <span className="rounded-full bg-[#0A84FF]/12 px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-accent-text)]">
                            Admin
                          </span>
                        )}
                        {member.isGuest && (
                          <span className="rounded-full bg-[var(--kf-bg-inset)] px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-text-secondary)]">
                            Guest
                          </span>
                        )}
                      </div>
                    </div>

                    <span
                      className={`kf-tabular shrink-0 text-[14px] font-bold ${
                        member.netBalanceIdr > 0
                          ? 'text-[var(--kf-success-text)]'
                          : member.netBalanceIdr < 0
                            ? 'text-[var(--kf-danger-text)]'
                            : 'text-[var(--kf-text-secondary)]'
                      }`}
                    >
                      {isBalanceHidden
                        ? 'Rp ••••••'
                        : member.netBalanceIdr > 0
                          ? `+${formatRupiah(member.netBalanceIdr)}`
                          : formatRupiah(member.netBalanceIdr)}
                    </span>
                  </div>
                );
              })}
            </div>
          </div>

          {/* Bagikan Tagihan ke WhatsApp */}
          <div className="kf-card space-y-3 rounded-[24px] p-4">
            <div>
              <h2 className="text-[15.5px] font-semibold text-[var(--kf-text-primary)]">
                Bagikan Tagihan ke WhatsApp
              </h2>
              <p className="mt-0.5 text-[12.5px] text-[var(--kf-text-secondary)]">
                Kirim ringkasan saldo dan daftar transfer grup langsung ke chat WhatsApp kos.
              </p>
            </div>

            <div className="flex gap-2">
              <a
                href={`https://wa.me/?text=${encodeURIComponent(buildWhatsAppSummaryText())}`}
                target="_blank"
                rel="noopener noreferrer"
                className="flex min-h-[46px] flex-1 items-center justify-center gap-2 rounded-2xl bg-[#047857] px-4 text-[14px] font-semibold text-white transition-transform hover:bg-[#065F46] active:scale-[0.98]"
              >
                <MessageCircle className="h-4 w-4" aria-hidden="true" />
                <span>Kirim ke WhatsApp</span>
              </a>

              <button
                type="button"
                onClick={() => void handleCopyWaText()}
                className="kf-inset flex min-h-[46px] items-center justify-center gap-1.5 rounded-2xl px-4 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
              >
                {copiedWaText ? (
                  <>
                    <Check className="h-4 w-4 text-[var(--kf-success-text)]" aria-hidden="true" />
                    <span>Tersalin</span>
                  </>
                ) : (
                  <>
                    <Copy className="h-4 w-4" aria-hidden="true" />
                    <span>Salin Teks</span>
                  </>
                )}
              </button>
            </div>
          </div>
        </>
      )}

      {/* Group Menu Sheet */}
      <BottomSheet
        open={menuOpen}
        onClose={() => setMenuOpen(false)}
        title={`Menu ${group.name}`}
      >
        <div className="space-y-2">
          <button
            type="button"
            onClick={() => {
              setMenuOpen(false);
              void handleCopyInviteCode();
            }}
            className="kf-card flex min-h-[50px] w-full items-center gap-3 rounded-2xl px-4 text-left text-[14.5px] font-semibold text-[var(--kf-text-primary)]"
          >
            <Copy className="h-4 w-4 text-[var(--kf-text-secondary)]" aria-hidden="true" />
            <span>Salin Kode Undangan ({group.inviteCode})</span>
          </button>

          <button
            type="button"
            onClick={() => {
              setMenuOpen(false);
              setQrSheetOpen(true);
            }}
            className="kf-card flex min-h-[50px] w-full items-center gap-3 rounded-2xl px-4 text-left text-[14.5px] font-semibold text-[var(--kf-text-primary)]"
          >
            <QrCode className="h-4 w-4 text-[var(--kf-text-secondary)]" aria-hidden="true" />
            <span>Tampilkan QR Undangan</span>
          </button>

          {isCurrentUserAdmin && (
            <button
              type="button"
              onClick={() => {
                setMenuOpen(false);
                setManageMembersOpen(true);
              }}
              className="kf-card flex min-h-[50px] w-full items-center gap-3 rounded-2xl px-4 text-left text-[14.5px] font-semibold text-[var(--kf-text-primary)]"
            >
              <Users className="h-4 w-4 text-[var(--kf-text-secondary)]" aria-hidden="true" />
              <span>Kelola Anggota Grup</span>
            </button>
          )}

          <button
            type="button"
            onClick={() => {
              setMenuOpen(false);
              setLeaveConfirmOpen(true);
            }}
            className="flex min-h-[50px] w-full items-center gap-3 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] px-4 text-left text-[14.5px] font-semibold text-[var(--kf-danger-text)]"
          >
            <LogOut className="h-4 w-4" aria-hidden="true" />
            <span>Keluar dari Grup</span>
          </button>

          {isCurrentUserAdmin && (
            <button
              type="button"
              onClick={() => {
                setMenuOpen(false);
                setDeleteConfirmOpen(true);
              }}
              className="flex min-h-[50px] w-full items-center gap-3 rounded-2xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] px-4 text-left text-[14.5px] font-semibold text-[var(--kf-danger-text)]"
            >
              <Trash2 className="h-4 w-4" aria-hidden="true" />
              <span>Hapus Grup</span>
            </button>
          )}
        </div>
      </BottomSheet>

      {/* Reject Settlement Reason Sheet */}
      <BottomSheet
        open={Boolean(rejectTarget)}
        onClose={() => setRejectTarget(null)}
        title="Tolak Pelunasan"
        subtitle={
          rejectTarget
            ? `Tolak pengajuan ${formatRupiah(rejectTarget.settlement.amountIdr)} dari ${rejectTarget.fromDisplayName}.`
            : undefined
        }
        footer={
          <button
            type="button"
            disabled={isRejecting}
            onClick={() => void handleSubmitReject()}
            className="flex h-[50px] w-full items-center justify-center rounded-2xl bg-[#DC2626] text-[16px] font-semibold text-white disabled:opacity-60"
          >
            {isRejecting ? 'Menolak...' : 'Tolak Pelunasan'}
          </button>
        }
      >
        <div className="space-y-3">
          <label
            htmlFor="reject-reason-input"
            className="block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Alasan Penolakan (Min. 3 Karakter)
          </label>
          <input
            id="reject-reason-input"
            type="text"
            value={rejectReason}
            onChange={(e) => setRejectReason(e.target.value)}
            placeholder="Contoh: Dana belum masuk ke rekening"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none"
          />
          {rejectError && <ErrorBanner message={rejectError} />}
        </div>
      </BottomSheet>

      {/* Leave Group Confirmation Sheet */}
      <BottomSheet
        open={leaveConfirmOpen}
        onClose={() => setLeaveConfirmOpen(false)}
        title="Keluar dari Grup?"
        subtitle="Anda hanya dapat keluar apabila saldo bersih Anda di grup ini tepat Rp0."
      >
        <div className="flex gap-2.5">
          <button
            type="button"
            disabled={isGroupMutating}
            onClick={() => void handleLeaveGroup()}
            className="flex min-h-[48px] flex-1 items-center justify-center rounded-2xl bg-[#DC2626] text-[15px] font-semibold text-white disabled:opacity-60"
          >
            {isGroupMutating ? 'Memproses...' : 'Ya, Keluar'}
          </button>
          <button
            type="button"
            disabled={isGroupMutating}
            onClick={() => setLeaveConfirmOpen(false)}
            className="kf-card flex min-h-[48px] flex-1 items-center justify-center rounded-2xl text-[15px] font-semibold text-[var(--kf-text-primary)]"
          >
            Batal
          </button>
        </div>
      </BottomSheet>

      {/* Delete Group Confirmation Sheet */}
      <BottomSheet
        open={deleteConfirmOpen}
        onClose={() => setDeleteConfirmOpen(false)}
        title="Hapus Grup Permanen?"
        subtitle="Grup hanya dapat dihapus oleh Admin jika seluruh saldo anggota tepat Rp0 dan tanpa pelunasan pending."
      >
        <div className="space-y-4">
          {!canDeleteGroup && (
            <ErrorBanner message="Masih ada saldo anggota yang belum Rp0 atau pelunasan berstatus pending." />
          )}
          <div className="flex gap-2.5">
            <button
              type="button"
              disabled={!canDeleteGroup || isGroupMutating}
              onClick={() => void handleDeleteGroup()}
              className="flex min-h-[48px] flex-1 items-center justify-center rounded-2xl bg-[#DC2626] text-[15px] font-semibold text-white disabled:opacity-45"
            >
              {isGroupMutating ? 'Menghapus...' : 'Ya, Hapus Grup'}
            </button>
            <button
              type="button"
              disabled={isGroupMutating}
              onClick={() => setDeleteConfirmOpen(false)}
              className="kf-card flex min-h-[48px] flex-1 items-center justify-center rounded-2xl text-[15px] font-semibold text-[var(--kf-text-primary)]"
            >
              Batal
            </button>
          </div>
        </div>
      </BottomSheet>

      {/* Sub-sheets */}
      <GroupQrInviteSheet
        open={qrSheetOpen}
        group={group}
        onClose={() => setQrSheetOpen(false)}
      />

      <AddGuestSheet
        open={guestSheetOpen}
        groupId={group.id}
        onClose={() => setGuestSheetOpen(false)}
        onAdded={(guest) => {
          void loadGroupDetail();
          onShowFeedback(
            'success',
            'Tamu Ditambahkan',
            `${guest.displayName} kini terdaftar sebagai anggota tamu.`
          );
        }}
      />

      <ManageMembersSheet
        open={manageMembersOpen}
        groupId={group.id}
        currentUserId={user?.id ?? null}
        isBalanceHidden={isBalanceHidden}
        onClose={() => setManageMembersOpen(false)}
        onMemberRemoved={(msg) => {
          void loadGroupDetail();
          onShowFeedback('success', 'Anggota Diperbarui', msg);
        }}
      />

      <GroupExpenseSheet
        open={expenseSheetOpen}
        group={group}
        members={activeMembers}
        editingDetail={editingDetail}
        onClose={() => {
          setExpenseSheetOpen(false);
          setEditingDetail(null);
        }}
        onSaved={(title, message) => {
          void loadGroupDetail();
          onShowFeedback('success', title, message);
        }}
      />

      <GroupSplitDetailSheet
        open={Boolean(selectedSplitTx)}
        transaction={selectedSplitTx}
        onClose={() => setSelectedSplitTx(null)}
        onEditSplit={(detail) => {
          setEditingDetail(detail);
          setExpenseSheetOpen(true);
        }}
        onDeleted={(title, message) => {
          void loadGroupDetail();
          onShowFeedback('success', title, message);
        }}
      />

      <SettlementSheet
        open={settlementSheetOpen}
        groupId={group.id}
        members={activeMembers}
        myMemberId={myMemberId}
        prefilledDebt={prefilledDebt}
        onClose={() => {
          setSettlementSheetOpen(false);
          setPrefilledDebt(null);
        }}
        onSuccess={(title, message) => {
          void loadGroupDetail();
          onShowFeedback('success', title, message);
        }}
      />
    </section>
  );
}
