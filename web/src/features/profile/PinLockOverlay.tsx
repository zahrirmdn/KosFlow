import { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import { Delete, LockKeyhole, LogOut } from 'lucide-react';
import { clearPinCode, verifyPinCode } from '../../lib/pinLock';

interface PinLockOverlayProps {
  open: boolean;
  userName?: string | null;
  onUnlock: () => void;
  onForceLogout: () => void;
}

const KEYPAD_DIGITS = ['1', '2', '3', '4', '5', '6', '7', '8', '9'];

export function PinLockOverlay({
  open,
  userName,
  onUnlock,
  onForceLogout,
}: PinLockOverlayProps) {
  const [digits, setDigits] = useState('');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [isVerifying, setIsVerifying] = useState(false);
  const [confirmLogout, setConfirmLogout] = useState(false);

  useEffect(() => {
    if (!open) return;
    setDigits('');
    setErrorMessage(null);
    setIsVerifying(false);
    setConfirmLogout(false);
  }, [open]);

  if (!open || typeof document === 'undefined') {
    return null;
  }

  async function checkPin(candidate: string) {
    setIsVerifying(true);
    setErrorMessage(null);
    try {
      const ok = await verifyPinCode(candidate);
      if (ok) {
        setDigits('');
        onUnlock();
      } else {
        setErrorMessage('PIN salah. Periksa kembali 6 angka PIN kamu.');
        setDigits('');
      }
    } finally {
      setIsVerifying(false);
    }
  }

  function handleDigitPress(digit: string) {
    if (isVerifying || digits.length >= 6) return;
    setErrorMessage(null);
    const next = `${digits}${digit}`;
    setDigits(next);
    if (next.length === 6) {
      void checkPin(next);
    }
  }

  function handleBackspace() {
    if (isVerifying || digits.length === 0) return;
    setDigits((prev) => prev.slice(0, -1));
  }

  function handleConfirmLogout() {
    clearPinCode();
    onForceLogout();
  }

  return createPortal(
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Kunci Keamanan KosFlow"
      className="fixed inset-0 z-[100] flex min-h-dvh flex-col items-center justify-center bg-[var(--kf-bg-canvas)]/95 px-6 py-8 backdrop-blur-xl"
      style={{
        paddingTop: 'max(24px, env(safe-area-inset-top))',
        paddingBottom: 'max(24px, env(safe-area-inset-bottom))',
      }}
    >
      <div className="flex w-full max-w-[340px] flex-col items-center text-center">
        <div className="mb-4 flex h-14 w-14 items-center justify-center rounded-[20px] bg-[#0A84FF]/14 text-[var(--kf-accent-text)]">
          <LockKeyhole className="h-6 w-6" aria-hidden="true" />
        </div>

        <h2 className="text-[20px] font-bold tracking-tight text-[var(--kf-text-primary)]">
          KosFlow Terkunci
        </h2>
        <p className="mt-1 text-[13px] text-[var(--kf-text-secondary)]">
          {userName
            ? `Masukkan PIN 6-digit untuk melanjutkan sesi ${userName}.`
            : 'Masukkan PIN 6-digit untuk membuka aplikasi.'}
        </p>

        {/* 6-dot PIN indicator */}
        <div
          className="my-6 flex items-center justify-center gap-3.5"
          aria-label={`Telah terisi ${digits.length} dari 6 digit PIN`}
        >
          {Array.from({ length: 6 }).map((_, index) => {
            const filled = index < digits.length;
            return (
              <span
                key={index}
                className={`h-4 w-4 rounded-full transition-all duration-150 ${
                  filled
                    ? 'scale-110 bg-[#0A84FF]'
                    : 'border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)]'
                }`}
              />
            );
          })}
        </div>

        <div className="mb-4 min-h-[20px]">
          {errorMessage && (
            <p
              role="alert"
              className="text-[13px] font-semibold text-[var(--kf-danger-text)]"
            >
              {errorMessage}
            </p>
          )}
        </div>

        {/* Keypad */}
        <div className="grid w-full max-w-[280px] grid-cols-3 gap-3">
          {KEYPAD_DIGITS.map((digit) => (
            <button
              key={digit}
              type="button"
              disabled={isVerifying}
              onClick={() => handleDigitPress(digit)}
              className="kf-card kf-tabular flex h-14 items-center justify-center rounded-[18px] text-[22px] font-semibold text-[var(--kf-text-primary)] transition active:scale-95 disabled:opacity-50"
            >
              {digit}
            </button>
          ))}
          <div aria-hidden="true" />
          <button
            type="button"
            disabled={isVerifying}
            onClick={() => handleDigitPress('0')}
            className="kf-card kf-tabular flex h-14 items-center justify-center rounded-[18px] text-[22px] font-semibold text-[var(--kf-text-primary)] transition active:scale-95 disabled:opacity-50"
          >
            0
          </button>
          <button
            type="button"
            disabled={isVerifying || digits.length === 0}
            onClick={handleBackspace}
            aria-label="Hapus 1 angka PIN"
            className="flex h-14 items-center justify-center rounded-[18px] text-[var(--kf-text-primary)] transition hover:bg-[var(--kf-bg-inset)] active:scale-95 disabled:opacity-40"
          >
            <Delete className="h-5 w-5" aria-hidden="true" />
          </button>
        </div>

        {/* Forgot PIN -> Logout */}
        <div className="mt-7 w-full">
          {!confirmLogout ? (
            <button
              type="button"
              onClick={() => setConfirmLogout(true)}
              className="inline-flex min-h-[44px] items-center justify-center gap-1.5 px-3 text-[13px] font-semibold text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]"
            >
              <span>Lupa PIN? Keluar akun</span>
            </button>
          ) : (
            <div className="kf-card flex flex-col gap-2 rounded-[18px] p-3.5 text-center">
              <p className="text-[12px] text-[var(--kf-text-secondary)]">
                Keluar akun akan menghapus kunci PIN lokal dan meminta login ulang.
              </p>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setConfirmLogout(false)}
                  className="min-h-[44px] flex-1 rounded-[12px] border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] text-[13px] font-semibold text-[var(--kf-text-primary)]"
                >
                  Batal
                </button>
                <button
                  type="button"
                  onClick={handleConfirmLogout}
                  className="flex min-h-[44px] flex-1 items-center justify-center gap-1.5 rounded-[12px] bg-[var(--kf-danger-text)] text-[13px] font-semibold text-white"
                >
                  <LogOut className="h-3.5 w-3.5" aria-hidden="true" />
                  <span>Keluar</span>
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body
  );
}
