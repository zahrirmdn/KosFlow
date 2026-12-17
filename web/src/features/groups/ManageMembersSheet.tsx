import { useCallback, useEffect, useState } from 'react';
import { Trash2 } from 'lucide-react';
import { AvatarBadge } from '../../components/ui/AvatarBadge';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatRupiah } from '../../lib/format';
import type { GroupMemberManagementItemDTO } from '../../lib/types';

interface ManageMembersSheetProps {
  open: boolean;
  groupId: string;
  currentUserId: string | null;
  isBalanceHidden: boolean;
  onClose: () => void;
  onMemberRemoved: (message: string) => void;
}

export function ManageMembersSheet({
  open,
  groupId,
  currentUserId,
  isBalanceHidden,
  onClose,
  onMemberRemoved,
}: ManageMembersSheetProps) {
  const [members, setMembers] = useState<GroupMemberManagementItemDTO[]>([]);
  const [isLoading, setIsLoading] = useState(false);
  const [confirmMemberId, setConfirmMemberId] = useState<string | null>(null);
  const [removingId, setRemovingId] = useState<string | null>(null);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const loadMembers = useCallback(async () => {
    setIsLoading(true);
    setErrorMessage(null);
    try {
      const res = await kosFlowApi.getGroupMembersManagement(groupId);
      setMembers(res.members);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memuat daftar anggota grup.'
      );
    } finally {
      setIsLoading(false);
    }
  }, [groupId]);

  useEffect(() => {
    if (!open) {
      setConfirmMemberId(null);
      setErrorMessage(null);
      return;
    }
    void loadMembers();
  }, [open, loadMembers]);

  const handleRemove = async (member: GroupMemberManagementItemDTO) => {
    setErrorMessage(null);
    setRemovingId(member.memberId);
    try {
      const res = await kosFlowApi.removeGroupMember(groupId, member.memberId);
      setConfirmMemberId(null);
      await loadMembers();
      onMemberRemoved(
        res.action === 'deleted'
          ? `${member.displayName} dihapus permanen dari grup.`
          : `${member.displayName} dinonaktifkan dari grup.`
      );
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menghapus anggota.'
      );
    } finally {
      setRemovingId(null);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="Kelola Anggota Grup"
      subtitle="Anggota hanya dapat dihapus jika saldo bersihnya tepat Rp0 dan tanpa pelunasan pending."
    >
      <div className="space-y-3">
        {errorMessage && <ErrorBanner message={errorMessage} onRetry={() => void loadMembers()} />}

        {isLoading && members.length === 0 ? (
          <SkeletonCard height={140} label="Memuat anggota grup" />
        ) : (
          <div className="space-y-2.5">
            {members.map((member) => {
              const isSelf = Boolean(currentUserId && member.userId === currentUserId);
              const isSettledZero = member.netBalanceIdr === 0;
              const isPending = member.status === 'pending';
              const canRemove = member.isActive && !isSelf && isSettledZero && !isPending;
              const isConfirming = confirmMemberId === member.memberId;
              const isRemoving = removingId === member.memberId;

              return (
                <div key={member.memberId} className="kf-card rounded-2xl p-3.5">
                  <div className="flex items-center justify-between gap-3">
                    <div className="flex min-w-0 items-center gap-3">
                      <AvatarBadge
                        name={member.displayName}
                        avatarUrl={member.avatarUrl}
                        size={40}
                      />
                      <div className="min-w-0">
                        <div className="flex flex-wrap items-center gap-1.5">
                          <p className="truncate text-[14.5px] font-semibold text-[var(--kf-text-primary)]">
                            {member.displayName}
                          </p>
                          {member.role === 'admin' && (
                            <span className="rounded-full bg-[#0A84FF]/12 px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-accent-text)]">
                              Admin
                            </span>
                          )}
                          {member.isGuest && (
                            <span className="rounded-full bg-[var(--kf-bg-inset)] px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-text-secondary)]">
                              Guest
                            </span>
                          )}
                          {!member.isActive && (
                            <span className="rounded-full bg-[var(--kf-bg-inset)] px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-text-secondary)]">
                              Nonaktif
                            </span>
                          )}
                        </div>
                        <p
                          className={`kf-tabular mt-0.5 text-[12.5px] font-medium ${
                            member.netBalanceIdr > 0
                              ? 'text-[var(--kf-success-text)]'
                              : member.netBalanceIdr < 0
                                ? 'text-[var(--kf-danger-text)]'
                                : 'text-[var(--kf-text-secondary)]'
                          }`}
                        >
                          Saldo: {formatRupiah(member.netBalanceIdr, { hidden: isBalanceHidden })}
                        </p>
                      </div>
                    </div>

                    {member.isActive && !isSelf && (
                      <button
                        type="button"
                        disabled={!canRemove || isRemoving}
                        onClick={() =>
                          setConfirmMemberId((prev) =>
                            prev === member.memberId ? null : member.memberId
                          )
                        }
                        aria-label={`Hapus ${member.displayName}`}
                        className="flex min-h-[40px] shrink-0 items-center gap-1 rounded-xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] px-3 text-[12.5px] font-semibold text-[var(--kf-danger-text)] disabled:opacity-45"
                      >
                        <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
                        <span>Hapus</span>
                      </button>
                    )}
                  </div>

                  {!isSelf && member.isActive && (!isSettledZero || isPending) && (
                    <p className="mt-2 text-[11.5px] text-[var(--kf-warning-text)]">
                      {isPending
                        ? 'Masih ada pengajuan pelunasan pending untuk anggota ini.'
                        : 'Lunasi saldo anggota hingga Rp0 sebelum menghapus.'}
                    </p>
                  )}

                  {isConfirming && (
                    <div className="mt-3 rounded-xl border border-[#EF4444]/30 bg-[var(--kf-danger-bg)] p-3">
                      <p className="text-[12.5px] font-medium text-[var(--kf-text-primary)]">
                        Keluarkan {member.displayName} dari grup?
                      </p>
                      <div className="mt-2.5 flex gap-2">
                        <button
                          type="button"
                          disabled={isRemoving}
                          onClick={() => void handleRemove(member)}
                          className="flex min-h-[38px] flex-1 items-center justify-center rounded-xl bg-[#DC2626] px-3 text-[12.5px] font-semibold text-white"
                        >
                          {isRemoving ? 'Memproses...' : 'Ya, Keluarkan'}
                        </button>
                        <button
                          type="button"
                          disabled={isRemoving}
                          onClick={() => setConfirmMemberId(null)}
                          className="kf-card flex min-h-[38px] flex-1 items-center justify-center rounded-xl px-3 text-[12.5px] font-semibold text-[var(--kf-text-primary)]"
                        >
                          Batal
                        </button>
                      </div>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </BottomSheet>
  );
}
