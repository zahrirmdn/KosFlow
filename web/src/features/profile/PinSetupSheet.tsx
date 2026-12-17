import { useEffect, useState } from 'react';
import { Delete, ShieldCheck } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { clearPinCode, savePinCode, verifyPinCode } from '../../lib/pinLock';

export type PinSetupMode = 'enable' | 'change' | 'disable';

interface PinSetupSheetProps {
  open: boolean;
  mode: PinSetupMode;
  onClose: () => void;
  onCompleted: (message: string) => void;
}

const KEYPAD_DIGITS = ['1', '2', '3', '4', '5', '6', '7', '8', '9'];

export function PinSetupSheet({
  open,
  mode,
  onClose,
  onCompleted,
}: PinSetupSheetProps) {
  const [step, setStep] = useState<'verify_old' | 'enter_new' | 'confirm_new'>(
    mode === 'enable' ? 'enter_new' : 'verify_old'
  );
  const [digits, setDigits] = useState('');
  const [firstNewPin, setFirstNewPin] = useState('');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [isBusy, setIsBusy] = useState(false);

  useEffect(() => {
    if (!open) return;
    setStep(mode === 'enable' ? 'enter_new' : 'verify_old');
    setDigits('');
    setFirstNewPin('');
    setErrorMessage(null);
    setIsBusy(false);
  }, [open, mode]);

  const title =
    mode === 'disable'
      ? 'Matikan Kunci PIN'
      : mode === 'change'
        ? 'Ubah PIN 6-Digit'
        : 'Aktifkan PIN 6-Digit';

  const promptText =
    step === 'verify_old'
      ? mode === 'disable'
        ? 'Masukkan PIN saat ini untuk menonaktifkan kunci aplikasi.'
        : 'Masukkan PIN lama terlebih dahulu.'
      : step === 'enter_new'
        ? 'Buat 6 digit angka PIN untuk mengunci aplikasi.'
        : 'Masukkan ulang 6 digit PIN baru untuk konfirmasi.';

  async function processCompletedPin(completedPin: string) {
    setIsBusy(true);
    setErrorMessage(null);
    try {
      if (step === 'verify_old') {
        const valid = await verifyPinCode(completedPin);
        if (!valid) {
          setErrorMessage('PIN saat ini salah. Silakan coba lagi.');
          setDigits('');
          return;
        }
        if (mode === 'disable') {
          clearPinCode();
          onClose();
          onCompleted('Kunci aplikasi PIN 6-digit berhasil dimatikan.');
          return;
        }
        setStep('enter_new');
        setDigits('');
        return;
      }

      if (step === 'enter_new') {
        setFirstNewPin(completedPin);
        setStep('confirm_new');
        setDigits('');
        return;
      }

      if (completedPin !== firstNewPin) {
        setErrorMessage('PIN konfirmasi tidak cocok. Mulai ulang dari PIN baru.');
        setFirstNewPin('');
        setStep('enter_new');
        setDigits('');
        return;
      }

      await savePinCode(completedPin);
      onClose();
      onCompleted(
        mode === 'change'
          ? 'PIN 6-digit berhasil diperbarui.'
          : 'Kunci aplikasi PIN 6-digit aktif.'
      );
    } catch (err) {
      setErrorMessage(
        err instanceof Error ? err.message : 'Gagal memproses PIN.'
      );
      setDigits('');
    } finally {
      setIsBusy(false);
    }
  }

  function handleDigitPress(digit: string) {
    if (isBusy || digits.length >= 6) return;
    setErrorMessage(null);
    const next = `${digits}${digit}`;
    setDigits(next);
    if (next.length === 6) {
      void processCompletedPin(next);
    }
  }

  function handleBackspace() {
    if (isBusy || digits.length === 0) return;
    setDigits((prev) => prev.slice(0, -1));
  }

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={title}
      subtitle="PIN disimpan terenkripsi lokal (SHA-256) di perangkat ini"
    >
      <div className="space-y-5 pb-3">
        <div className="kf-card flex flex-col items-center gap-4 rounded-[22px] p-5 text-center">
          <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-[#0A84FF]/12 text-[var(--kf-accent-text)]">
            <ShieldCheck className="h-5 w-5" aria-hidden="true" />
          </div>

          <p className="text-[14px] font-medium text-[var(--kf-text-primary)]">
            {promptText}
          </p>

          {/* 6-dot PIN indicator */}
          <div
            className="flex items-center justify-center gap-3.5"
            aria-label={`Telah terisi ${digits.length} dari 6 digit PIN`}
          >
            {Array.from({ length: 6 }).map((_, index) => {
              const filled = index < digits.length;
              return (
                <span
                  key={index}
                  className={`h-3.5 w-3.5 rounded-full transition-all duration-150 ${
                    filled
                      ? 'scale-110 bg-[#0A84FF]'
                      : 'border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)]'
                  }`}
                />
              );
            })}
          </div>

          {errorMessage && (
            <p
              role="alert"
              className="text-[13px] font-semibold text-[var(--kf-danger-text)]"
            >
              {errorMessage}
            </p>
          )}
        </div>

        {/* Tactile Numeric Keypad */}
        <div className="mx-auto grid max-w-[280px] grid-cols-3 gap-3">
          {KEYPAD_DIGITS.map((digit) => (
            <button
              key={digit}
              type="button"
              disabled={isBusy}
              onClick={() => handleDigitPress(digit)}
              className="kf-card kf-tabular flex h-14 items-center justify-center rounded-[18px] text-[22px] font-semibold text-[var(--kf-text-primary)] transition active:scale-95 disabled:opacity-50"
            >
              {digit}
            </button>
          ))}
          <button
            type="button"
            disabled={isBusy}
            onClick={onClose}
            className="flex h-14 items-center justify-center rounded-[18px] text-[13px] font-semibold text-[var(--kf-text-secondary)] transition hover:bg-[var(--kf-bg-inset)]"
          >
            Batal
          </button>
          <button
            type="button"
            disabled={isBusy}
            onClick={() => handleDigitPress('0')}
            className="kf-card kf-tabular flex h-14 items-center justify-center rounded-[18px] text-[22px] font-semibold text-[var(--kf-text-primary)] transition active:scale-95 disabled:opacity-50"
          >
            0
          </button>
          <button
            type="button"
            disabled={isBusy || digits.length === 0}
            onClick={handleBackspace}
            aria-label="Hapus 1 angka PIN"
            className="flex h-14 items-center justify-center rounded-[18px] text-[var(--kf-text-primary)] transition hover:bg-[var(--kf-bg-inset)] active:scale-95 disabled:opacity-40"
          >
            <Delete className="h-5 w-5" aria-hidden="true" />
          </button>
        </div>
      </div>
    </BottomSheet>
  );
}
