import { useId, useState } from 'react';
import {
  Calendar,
  ChevronRight,
  CreditCard,
  Eye,
  EyeOff,
  KeyRound,
  LockKeyhole,
  LogOut,
  Monitor,
  Moon,
  Pencil,
  Phone,
  RefreshCw,
  Sun,
  Trash2,
  Wallet,
} from 'lucide-react';
import { AvatarBadge } from '../../components/ui/AvatarBadge';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError } from '../../lib/api';
import { clearPinCode, isPinEnabled } from '../../lib/pinLock';
import { useAuthStore } from '../../stores/authStore';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore, type ThemePreference } from '../../stores/themeStore';
import { ChangePasswordSheet } from './ChangePasswordSheet';
import { DeleteAccountSheet } from './DeleteAccountSheet';
import { EditProfileSheet } from './EditProfileSheet';
import { PinSetupSheet, type PinSetupMode } from './PinSetupSheet';

interface ProfileTabProps {
  onOpenWallets: () => void;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

export function ProfileTab({ onOpenWallets, onShowFeedback }: ProfileTabProps) {
  const {
    user,
    isRefreshingProfile,
    profileError,
    refreshMe,
    updateProfile,
    logout,
  } = useAuthStore();
  const { wallets, refreshAll } = useFinanceStore();
  const {
    themePreference,
    setThemePreference,
    isBalanceHidden,
    toggleBalanceHidden,
  } = useThemeStore();

  const paydaySelectId = useId();

  const [editProfileOpen, setEditProfileOpen] = useState(false);
  const [changePasswordOpen, setChangePasswordOpen] = useState(false);
  const [deleteAccountOpen, setDeleteAccountOpen] = useState(false);
  const [confirmLogoutOpen, setConfirmLogoutOpen] = useState(false);
  const [isUpdatingPayday, setIsUpdatingPayday] = useState(false);

  const [pinEnabled, setPinEnabled] = useState<boolean>(() => isPinEnabled());
  const [pinSheetOpen, setPinSheetOpen] = useState(false);
  const [pinSheetMode, setPinSheetMode] = useState<PinSetupMode>('enable');

  async function handlePaydayChange(newDay: number) {
    if (!user || newDay === user.paydayDay) return;
    setIsUpdatingPayday(true);
    try {
      await updateProfile({ paydayDay: newDay });
      await refreshAll({ silent: true });
      onShowFeedback(
        'success',
        'Siklus Gajian Diperbarui',
        `Periode bulanan kini dimulai setiap tanggal ${newDay}.`
      );
    } catch (err) {
      const msg =
        err instanceof ApiClientError
          ? err.message
          : 'Gagal memperbarui siklus gajian.';
      onShowFeedback('error', 'Gagal Menyimpan', msg);
    } finally {
      setIsUpdatingPayday(false);
    }
  }

  function handleTogglePin() {
    if (pinEnabled) {
      setPinSheetMode('disable');
    } else {
      setPinSheetMode('enable');
    }
    setPinSheetOpen(true);
  }

  function handleOpenChangePin() {
    setPinSheetMode('change');
    setPinSheetOpen(true);
  }

  function handlePinSetupCompleted(message: string) {
    setPinEnabled(isPinEnabled());
    onShowFeedback('success', 'Keamanan PIN', message);
  }

  function handleLogout() {
    clearPinCode();
    logout();
  }

  return (
    <section aria-label="Tab Profil" className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-[22px] font-bold tracking-tight text-[var(--kf-text-primary)]">
            Profil & Pengaturan
          </h1>
          <p className="text-[12px] text-[var(--kf-text-secondary)]">
            Kelola akun, siklus gajian, tampilan, dan keamanan aplikasi
          </p>
        </div>
        <button
          type="button"
          onClick={() => void refreshMe()}
          disabled={isRefreshingProfile}
          aria-label="Segarkan profil"
          className="flex h-11 w-11 items-center justify-center rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)] transition hover:bg-[var(--kf-bg-inset)] disabled:opacity-50"
        >
          <RefreshCw
            className={`h-4 w-4 ${isRefreshingProfile ? 'animate-spin' : ''}`}
            aria-hidden="true"
          />
        </button>
      </div>

      {profileError && !user && (
        <ErrorBanner message={profileError} onRetry={() => void refreshMe()} />
      )}

      {!user && isRefreshingProfile ? (
        <SkeletonCard height={180} label="Memuat profil pengguna" />
      ) : (
        <>
          {/* Hero Profile Card */}
          <div className="kf-card rounded-[24px] p-5">
            <div className="flex items-center gap-3.5">
              <AvatarBadge
                key={user?.avatarUrl ?? 'initials'}
                name={user?.name || 'Pengguna KosFlow'}
                avatarUrl={user?.avatarUrl}
                size={62}
              />
              <div className="min-w-0 flex-1">
                <p className="truncate text-[18px] font-bold text-[var(--kf-text-primary)]">
                  {user?.name || 'Pengguna KosFlow'}
                </p>
                <p className="truncate text-[13px] text-[var(--kf-text-secondary)]">
                  {user?.email || 'Akun Terhubung'}
                </p>
                <div className="mt-1 flex flex-wrap items-center gap-2 text-[12px] text-[var(--kf-text-secondary)]">
                  <span className="inline-flex items-center gap-1">
                    <Phone className="h-3.5 w-3.5" aria-hidden="true" />
                    <span>{user?.phoneNumber || 'WhatsApp belum diisi'}</span>
                  </span>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setEditProfileOpen(true)}
                aria-label="Edit profil"
                className="flex min-h-[44px] items-center gap-1.5 rounded-full bg-[#006BE6] px-3.5 text-[13px] font-semibold text-white transition hover:bg-[#005CC7]"
              >
                <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                <span>Edit</span>
              </button>
            </div>

            {user?.paymentAccountInfo && (
              <div className="mt-3.5 rounded-[16px] bg-[var(--kf-bg-inset)] px-3.5 py-2.5 text-[12px] text-[var(--kf-text-secondary)]">
                <span className="font-semibold text-[var(--kf-text-primary)]">
                  Info Transfer:
                </span>{' '}
                {user.paymentAccountInfo}
              </div>
            )}
          </div>

          {/* Group 1: Pengaturan Keuangan */}
          <div className="space-y-2">
            <h2 className="px-1 text-[12px] font-semibold uppercase tracking-wide text-[var(--kf-text-secondary)]">
              Pengaturan Keuangan
            </h2>
            <div className="kf-card divide-y divide-[var(--kf-border-subtle)] rounded-[22px]">
              <div className="flex items-center justify-between gap-3 px-4 py-3.5">
                <div className="flex min-w-0 items-center gap-3">
                  <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
                    <Calendar className="h-4 w-4" aria-hidden="true" />
                  </div>
                  <div className="min-w-0">
                    <label
                      htmlFor={paydaySelectId}
                      className="block text-[14px] font-semibold text-[var(--kf-text-primary)]"
                    >
                      Siklus Gajian Bulanan
                    </label>
                    <p className="text-[12px] text-[var(--kf-text-secondary)]">
                      Menentukan tanggal mulai periode Beranda & Anggaran
                    </p>
                  </div>
                </div>
                <select
                  id={paydaySelectId}
                  value={user?.paydayDay ?? 1}
                  disabled={isUpdatingPayday}
                  onChange={(e) => void handlePaydayChange(Number(e.target.value))}
                  className="kf-tabular min-h-[44px] shrink-0 rounded-[12px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3 text-base font-semibold text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none disabled:opacity-60"
                >
                  {Array.from({ length: 28 }, (_, i) => i + 1).map((day) => (
                    <option key={day} value={day}>
                      Tgl {day}
                    </option>
                  ))}
                </select>
              </div>

              <button
                type="button"
                onClick={onOpenWallets}
                className="flex min-h-[56px] w-full items-center justify-between gap-3 px-4 py-3 text-left transition hover:bg-[var(--kf-bg-inset)]/60"
              >
                <div className="flex items-center gap-3">
                  <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
                    <Wallet className="h-4 w-4" aria-hidden="true" />
                  </div>
                  <div>
                    <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                      Kelola Dompet & Arsip
                    </p>
                    <p className="text-[12px] text-[var(--kf-text-secondary)]">
                      {wallets.length} dompet aktif
                    </p>
                  </div>
                </div>
                <ChevronRight
                  className="h-4 w-4 text-[var(--kf-text-secondary)]"
                  aria-hidden="true"
                />
              </button>
            </div>
          </div>

          {/* Group 2: Keamanan & Tampilan */}
          <div className="space-y-2">
            <h2 className="px-1 text-[12px] font-semibold uppercase tracking-wide text-[var(--kf-text-secondary)]">
              Keamanan & Tampilan
            </h2>
            <div className="kf-card divide-y divide-[var(--kf-border-subtle)] rounded-[22px]">
              {/* Theme selector */}
              <div className="space-y-2.5 px-4 py-3.5">
                <div className="flex items-center gap-2 text-[14px] font-semibold text-[var(--kf-text-primary)]">
                  {themePreference === 'dark' ? (
                    <Moon className="h-4 w-4 text-[var(--kf-accent-text)]" aria-hidden="true" />
                  ) : themePreference === 'light' ? (
                    <Sun className="h-4 w-4 text-[var(--kf-accent-text)]" aria-hidden="true" />
                  ) : (
                    <Monitor className="h-4 w-4 text-[var(--kf-accent-text)]" aria-hidden="true" />
                  )}
                  <span>Tampilan Aplikasi</span>
                </div>
                <div
                  role="radiogroup"
                  aria-label="Pilih tema tampilan"
                  className="grid grid-cols-3 gap-1.5 rounded-[14px] bg-[var(--kf-bg-pill-track)] p-1"
                >
                  {(
                    [
                      { id: 'light', label: 'Terang' },
                      { id: 'dark', label: 'Gelap' },
                      { id: 'system', label: 'Sistem' },
                    ] as Array<{ id: ThemePreference; label: string }>
                  ).map((item) => {
                    const active = themePreference === item.id;
                    return (
                      <button
                        key={item.id}
                        type="button"
                        role="radio"
                        aria-checked={active}
                        onClick={() => setThemePreference(item.id)}
                        className={`min-h-[40px] rounded-[10px] text-[13px] font-semibold transition ${
                          active
                            ? 'bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)] shadow-xs'
                            : 'text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
                        }`}
                      >
                        {item.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Sembunyikan Saldo */}
              <div className="flex items-center justify-between gap-3 px-4 py-3.5">
                <div className="flex items-center gap-3">
                  <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)]">
                    {isBalanceHidden ? (
                      <EyeOff className="h-4 w-4" aria-hidden="true" />
                    ) : (
                      <Eye className="h-4 w-4" aria-hidden="true" />
                    )}
                  </div>
                  <div>
                    <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                      Sembunyikan Nominal Saldo
                    </p>
                    <p className="text-[12px] text-[var(--kf-text-secondary)]">
                      Tampilkan Rp •••••• di seluruh layar
                    </p>
                  </div>
                </div>
                <button
                  type="button"
                  role="switch"
                  aria-checked={isBalanceHidden}
                  aria-label="Sembunyikan nominal saldo"
                  onClick={toggleBalanceHidden}
                  className={`flex min-h-[44px] items-center px-1`}
                >
                  <span
                    className={`relative inline-flex h-7 w-12 items-center rounded-full transition-colors ${
                      isBalanceHidden ? 'bg-[#006BE6]' : 'bg-[var(--kf-bg-pill-track)]'
                    }`}
                  >
                    <span
                      className={`inline-block h-5 w-5 transform rounded-full bg-white shadow-xs transition-transform ${
                        isBalanceHidden ? 'translate-x-6' : 'translate-x-1'
                      }`}
                    />
                  </span>
                </button>
              </div>

              {/* PIN 6-Digit */}
              <div className="px-4 py-3.5">
                <div className="flex items-center justify-between gap-3">
                  <div className="flex items-center gap-3">
                    <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
                      <LockKeyhole className="h-4 w-4" aria-hidden="true" />
                    </div>
                    <div>
                      <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                        Kunci Aplikasi (PIN 6-Digit)
                      </p>
                      <p className="text-[12px] text-[var(--kf-text-secondary)]">
                        {pinEnabled
                          ? 'Aktif saat kembali dari latar belakang > 30 detik'
                          : 'Tambahkan PIN lokal sebelum membuka KosFlow'}
                      </p>
                    </div>
                  </div>
                  <button
                    type="button"
                    role="switch"
                    aria-checked={pinEnabled}
                    aria-label="Aktifkan kunci PIN 6 digit"
                    onClick={handleTogglePin}
                    className="flex min-h-[44px] items-center px-1"
                  >
                    <span
                      className={`relative inline-flex h-7 w-12 items-center rounded-full transition-colors ${
                        pinEnabled ? 'bg-[#006BE6]' : 'bg-[var(--kf-bg-pill-track)]'
                      }`}
                    >
                      <span
                        className={`inline-block h-5 w-5 transform rounded-full bg-white shadow-xs transition-transform ${
                          pinEnabled ? 'translate-x-6' : 'translate-x-1'
                        }`}
                      />
                    </span>
                  </button>
                </div>

                {pinEnabled && (
                  <div className="mt-2.5 pl-12">
                    <button
                      type="button"
                      onClick={handleOpenChangePin}
                      className="inline-flex min-h-[44px] items-center rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3.5 text-[12px] font-semibold text-[var(--kf-accent-text)] transition hover:opacity-85"
                    >
                      Ubah PIN 6-Digit
                    </button>
                  </div>
                )}
              </div>

              {/* Ubah Kata Sandi */}
              {user?.hasPassword ? (
                <button
                  type="button"
                  onClick={() => setChangePasswordOpen(true)}
                  className="flex min-h-[56px] w-full items-center justify-between gap-3 px-4 py-3 text-left transition hover:bg-[var(--kf-bg-inset)]/60"
                >
                  <div className="flex items-center gap-3">
                    <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)]">
                      <KeyRound className="h-4 w-4" aria-hidden="true" />
                    </div>
                    <div>
                      <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                        Ubah Kata Sandi
                      </p>
                      <p className="text-[12px] text-[var(--kf-text-secondary)]">
                        Perbarui kata sandi masuk akun Email kamu
                      </p>
                    </div>
                  </div>
                  <ChevronRight
                    className="h-4 w-4 text-[var(--kf-text-secondary)]"
                    aria-hidden="true"
                  />
                </button>
              ) : (
                <div className="flex items-center gap-3 px-4 py-3.5">
                  <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]">
                    <CreditCard className="h-4 w-4" aria-hidden="true" />
                  </div>
                  <div>
                    <p className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                      Login Tanpa Kata Sandi
                    </p>
                    <p className="text-[12px] text-[var(--kf-text-secondary)]">
                      Akun terhubung dengan Sign in with Apple
                    </p>
                  </div>
                </div>
              )}
            </div>
          </div>

          {/* Group 3: Zona Akun */}
          <div className="space-y-2">
            <h2 className="px-1 text-[12px] font-semibold uppercase tracking-wide text-[var(--kf-text-secondary)]">
              Zona Akun
            </h2>
            <div className="kf-card space-y-2.5 rounded-[22px] p-3.5">
              {!confirmLogoutOpen ? (
                <button
                  type="button"
                  onClick={() => setConfirmLogoutOpen(true)}
                  className="flex min-h-[48px] w-full items-center justify-center gap-2 rounded-[16px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-4 text-[15px] font-semibold text-[var(--kf-text-primary)] transition hover:opacity-90"
                >
                  <LogOut className="h-4 w-4" aria-hidden="true" />
                  <span>Keluar dari Akun</span>
                </button>
              ) : (
                <div className="space-y-2.5 rounded-[16px] bg-[var(--kf-bg-inset)] p-3.5">
                  <p className="text-[13px] font-medium text-[var(--kf-text-primary)]">
                    Yakin ingin keluar dari akun {user?.name}?
                  </p>
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setConfirmLogoutOpen(false)}
                      className="min-h-[44px] flex-1 rounded-[12px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[13px] font-semibold text-[var(--kf-text-primary)]"
                    >
                      Batal
                    </button>
                    <button
                      type="button"
                      onClick={handleLogout}
                      className="min-h-[44px] flex-1 rounded-[12px] bg-[#1F1F24] text-[13px] font-semibold text-white"
                    >
                      Ya, Keluar
                    </button>
                  </div>
                </div>
              )}

              <button
                type="button"
                onClick={() => setDeleteAccountOpen(true)}
                className="flex min-h-[48px] w-full items-center justify-center gap-2 rounded-[16px] border border-[var(--kf-danger-fill)]/25 bg-[var(--kf-danger-bg)] px-4 text-[14px] font-semibold text-[var(--kf-danger-text)] transition hover:opacity-90"
              >
                <Trash2 className="h-4 w-4" aria-hidden="true" />
                <span>Hapus Akun Permanen</span>
              </button>
            </div>
          </div>
        </>
      )}

      <EditProfileSheet
        open={editProfileOpen}
        onClose={() => setEditProfileOpen(false)}
        onSuccess={(msg) => onShowFeedback('success', 'Profil Diperbarui', msg)}
        onError={(msg) => onShowFeedback('error', 'Gagal Memperbarui Profil', msg)}
      />

      <ChangePasswordSheet
        open={changePasswordOpen}
        onClose={() => setChangePasswordOpen(false)}
        onSuccess={(msg) => onShowFeedback('success', 'Kata Sandi Diperbarui', msg)}
        onError={(msg) => onShowFeedback('error', 'Gagal Mengubah Sandi', msg)}
      />

      <DeleteAccountSheet
        open={deleteAccountOpen}
        onClose={() => setDeleteAccountOpen(false)}
        onError={(msg) => onShowFeedback('error', 'Penghapusan Ditolak', msg)}
      />

      <PinSetupSheet
        open={pinSheetOpen}
        mode={pinSheetMode}
        onClose={() => setPinSheetOpen(false)}
        onCompleted={handlePinSetupCompleted}
      />
    </section>
  );
}
