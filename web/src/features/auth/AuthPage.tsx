import { useState } from 'react';
import { Mail, Ticket } from 'lucide-react';
import { AppShell } from '../../components/ui/AppShell';
import { FeedbackOverlay } from '../../components/ui/FeedbackOverlay';
import { useAuthStore } from '../../stores/authStore';
import { EmailAuthSheet, type AuthMode } from './EmailAuthSheet';

function AppleGlyph({ className = 'h-4 w-4' }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" fill="currentColor" className={className} aria-hidden="true">
      <path d="M16.365 1.43c0 1.14-.493 2.27-1.177 3.08-.744.9-1.99 1.57-2.987 1.57-.12 0-.23-.02-.3-.03-.01-.06-.04-.22-.04-.39 0-1.15.572-2.27 1.206-2.98.804-.94 2.142-1.64 3.248-1.68.03.13.05.28.05.43zm4.565 15.71c-.03.07-.463 1.58-1.518 3.12-.945 1.34-1.94 2.71-3.43 2.71-1.517 0-1.9-.88-3.63-.88-1.698 0-2.302.91-3.67.91-1.377 0-2.332-1.26-3.428-2.8-1.287-1.82-2.323-4.63-2.323-7.28 0-4.28 2.797-6.55 5.552-6.55 1.448 0 2.675.95 3.6.95.865 0 2.222-1.01 3.902-1.01.613 0 2.886.06 4.374 2.19-.13.09-2.383 1.37-2.383 4.19 0 3.26 2.854 4.42 2.955 4.45z" />
    </svg>
  );
}

export function AuthPage() {
  const { pendingInviteCode } = useAuthStore();
  const [sheetOpen, setSheetOpen] = useState(false);
  const [sheetMode, setSheetMode] = useState<AuthMode>('login');
  const [showAppleComingSoon, setShowAppleComingSoon] = useState(false);

  const openEmailSheet = (mode: AuthMode) => {
    setSheetMode(mode);
    setSheetOpen(true);
  };

  return (
    <AppShell>
      <main className="relative flex min-h-dvh flex-col justify-between md:min-h-[calc(100dvh-2.5rem)]">
        {/* Top Blue Gradient Wash */}
        <div
          className="pointer-events-none absolute inset-x-0 top-0 h-[320px] md:rounded-t-[36px]"
          style={{
            background:
              'linear-gradient(180deg, rgba(10, 132, 255, 0.24) 0%, rgba(10, 132, 255, 0.08) 55%, rgba(10, 132, 255, 0) 100%)',
          }}
          aria-hidden="true"
        />

        {/* Hero Logo + Editorial Copy */}
        <section
          className="relative flex flex-1 flex-col items-center justify-center px-6 text-center"
          style={{ paddingTop: 'calc(36px + env(safe-area-inset-top))' }}
        >
          <div className="mb-8 flex items-center justify-center">
            <img
              src="/icons/splash-logo.png"
              alt="Logo KosFlow"
              width={116}
              height={116}
              fetchPriority="high"
              className="h-[116px] w-[116px] rounded-[28px] border border-white/40 object-cover shadow-[0_14px_28px_rgba(10,132,255,0.22)] dark:border-white/20"
            />
          </div>

          <p className="mb-3 text-[15px] font-medium text-[var(--kf-text-secondary)]">KosFlow</p>

          <h1 className="max-w-[310px] text-[28px] font-bold leading-[1.18] tracking-[-0.02em] text-[var(--kf-text-primary)]">
            Atur Keuangan &amp; Patungan Tanpa Ribet
          </h1>

          <p className="mt-4 max-w-[308px] text-[14px] leading-relaxed text-[var(--kf-text-secondary)]">
            Catat saldo dompet, bagi tagihan kos, dan pantau anggaran bulanan dalam satu aplikasi.
          </p>

          {pendingInviteCode && (
            <div
              role="status"
              className="mt-5 flex max-w-[320px] items-center gap-2 rounded-2xl border border-[#0A84FF]/25 bg-[#0A84FF]/10 px-3.5 py-2.5 text-left text-[12.5px] font-medium text-[var(--kf-text-primary)]"
            >
              <Ticket className="h-4 w-4 shrink-0 text-[var(--kf-accent-text)]" aria-hidden="true" />
              <span>
                Kode undangan <strong className="font-bold">{pendingInviteCode}</strong> tersimpan.
                Masuk atau daftar untuk bergabung ke grup.
              </span>
            </div>
          )}
        </section>

        {/* Bottom Action Stack */}
        <section className="relative px-6 pb-4 pt-6">
          <div className="flex flex-col gap-3.5">
            <button
              type="button"
              onClick={() => openEmailSheet('login')}
              className="flex h-[54px] w-full items-center justify-center gap-2.5 rounded-2xl bg-[#0A84FF] px-5 text-[18px] font-semibold text-white shadow-[0_10px_22px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98]"
            >
              <Mail className="h-[19px] w-[19px]" strokeWidth={2.2} aria-hidden="true" />
              <span>Lanjutkan dengan Email</span>
            </button>

            <button
              type="button"
              onClick={() => setShowAppleComingSoon(true)}
              className="kf-card flex h-[54px] w-full items-center justify-between rounded-2xl px-4 text-[var(--kf-text-primary)] transition-transform active:scale-[0.98]"
            >
              <span className="w-[78px] shrink-0" aria-hidden="true" />
              <span className="flex items-center justify-center gap-2 text-[15.5px] font-semibold">
                <AppleGlyph className="h-[17px] w-[17px]" />
                <span>Lanjutkan dengan Apple</span>
              </span>
              <span className="rounded-full bg-[var(--kf-bg-inset)] px-2.5 py-1 text-[11px] font-semibold text-[var(--kf-text-secondary)]">
                Segera Hadir
              </span>
            </button>

            <button
              type="button"
              onClick={() => openEmailSheet('register')}
              className="flex min-h-[44px] w-full items-center justify-center text-[14px] font-medium text-[var(--kf-text-secondary)] underline underline-offset-4 hover:text-[var(--kf-text-primary)]"
            >
              Belum punya akun? Daftar sekarang
            </button>
          </div>
        </section>
      </main>

      <EmailAuthSheet
        open={sheetOpen}
        initialMode={sheetMode}
        onClose={() => setSheetOpen(false)}
      />

      <FeedbackOverlay
        open={showAppleComingSoon}
        kind="coming-soon"
        title="Segera Hadir"
        message="Masuk dengan Apple sedang kami siapkan. Gunakan Email untuk mengakses akun KosFlow kamu sekarang."
        primaryButtonLabel="Lanjutkan dengan Email"
        onPrimaryAction={() => {
          setShowAppleComingSoon(false);
          openEmailSheet('login');
        }}
        secondaryButtonLabel="Mengerti"
        onClose={() => setShowAppleComingSoon(false)}
        iconSlot={<AppleGlyph className="h-8 w-8" />}
      />
    </AppShell>
  );
}
