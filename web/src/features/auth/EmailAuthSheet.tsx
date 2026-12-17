import { useEffect, useId, useState, type FormEvent } from 'react';
import { Eye, EyeOff, Lock, Mail, User } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError } from '../../lib/api';
import { useAuthStore } from '../../stores/authStore';

export type AuthMode = 'login' | 'register';

interface EmailAuthSheetProps {
  open: boolean;
  initialMode: AuthMode;
  onClose: () => void;
  onSuccess?: (mode: AuthMode, userName: string) => void;
}

export function EmailAuthSheet({
  open,
  initialMode,
  onClose,
  onSuccess,
}: EmailAuthSheetProps) {
  const { login, register } = useAuthStore();
  const [mode, setMode] = useState<AuthMode>(initialMode);
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const nameId = useId();
  const emailId = useId();
  const passwordId = useId();

  useEffect(() => {
    if (open) {
      setMode(initialMode);
      setErrorMessage(null);
      setShowPassword(false);
    }
  }, [open, initialMode]);

  const switchMode = (nextMode: AuthMode) => {
    setMode(nextMode);
    setErrorMessage(null);
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const trimmedEmail = email.trim();
    const trimmedName = name.trim();

    if (mode === 'register' && !trimmedName) {
      setErrorMessage('Nama lengkap wajib diisi saat mendaftar.');
      return;
    }
    if (!trimmedEmail || !password) {
      setErrorMessage('Email dan kata sandi wajib diisi.');
      return;
    }
    if (mode === 'register' && password.length < 8) {
      setErrorMessage('Kata sandi minimal 8 karakter.');
      return;
    }

    setIsSubmitting(true);
    try {
      const user =
        mode === 'login'
          ? await login(trimmedEmail, password)
          : await register(trimmedName, trimmedEmail, password);
      onClose();
      onSuccess?.(mode, user.name);
    } catch (err) {
      if (err instanceof ApiClientError) {
        setErrorMessage(err.message);
      } else {
        setErrorMessage('Gagal menghubungi server. Coba beberapa saat lagi.');
      }
    } finally {
      setIsSubmitting(false);
    }
  };

  const title = mode === 'login' ? 'Selamat Datang Kembali' : 'Buat Akun KosFlow';
  const subtitle =
    mode === 'login'
      ? 'Masuk dengan email untuk lanjut mencatat keuangan.'
      : 'Mulai atur saldo dompet dan patungan kos lebih rapi.';

  return (
    <BottomSheet open={open} onClose={onClose} title={title} subtitle={subtitle}>
      <div
        role="tablist"
        aria-label="Pilih mode autentikasi"
        className="mb-5 grid grid-cols-2 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
      >
        <button
          type="button"
          role="tab"
          aria-selected={mode === 'login'}
          onClick={() => switchMode('login')}
          className={`h-10 rounded-full text-[13.5px] transition-all ${
            mode === 'login'
              ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
              : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
          }`}
        >
          Masuk
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={mode === 'register'}
          onClick={() => switchMode('register')}
          className={`h-10 rounded-full text-[13.5px] transition-all ${
            mode === 'register'
              ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
              : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
          }`}
        >
          Daftar
        </button>
      </div>

      <form onSubmit={handleSubmit} className="space-y-3.5" noValidate>
        {mode === 'register' && (
          <div>
            <label
              htmlFor={nameId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Nama Lengkap
            </label>
            <div className="kf-card flex h-[52px] items-center gap-2.5 rounded-[14px] pl-2.5 pr-3.5 transition-colors focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
              <span
                className="flex h-[30px] w-[30px] shrink-0 items-center justify-center rounded-lg bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]"
                aria-hidden="true"
              >
                <User className="h-3.5 w-3.5" />
              </span>
              <input
                id={nameId}
                type="text"
                name="name"
                autoComplete="name"
                placeholder="Nama lengkap Anda"
                value={name}
                onChange={(e) => setName(e.target.value)}
                disabled={isSubmitting}
                className="w-full bg-transparent text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>
          </div>
        )}

        <div>
          <label
            htmlFor={emailId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Email
          </label>
          <div className="kf-card flex h-[52px] items-center gap-2.5 rounded-[14px] pl-2.5 pr-3.5 transition-colors focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
            <span
              className="flex h-[30px] w-[30px] shrink-0 items-center justify-center rounded-lg bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]"
              aria-hidden="true"
            >
              <Mail className="h-3.5 w-3.5" />
            </span>
            <input
              id={emailId}
              type="email"
              name="email"
              inputMode="email"
              autoCapitalize="none"
              autoCorrect="off"
              autoComplete="email"
              placeholder="nama@email.com"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              disabled={isSubmitting}
              className="w-full bg-transparent text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
            />
          </div>
        </div>

        <div>
          <label
            htmlFor={passwordId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Kata Sandi
          </label>
          <div className="kf-card flex h-[52px] items-center gap-2.5 rounded-[14px] pl-2.5 pr-1.5 transition-colors focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
            <span
              className="flex h-[30px] w-[30px] shrink-0 items-center justify-center rounded-lg bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]"
              aria-hidden="true"
            >
              <Lock className="h-3.5 w-3.5" />
            </span>
            <input
              id={passwordId}
              type={showPassword ? 'text' : 'password'}
              name="password"
              autoComplete={mode === 'login' ? 'current-password' : 'new-password'}
              placeholder={mode === 'login' ? 'Masukkan kata sandi' : 'Minimal 8 karakter'}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              disabled={isSubmitting}
              className="w-full bg-transparent text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
            />
            <button
              type="button"
              onClick={() => setShowPassword((prev) => !prev)}
              aria-label={showPassword ? 'Sembunyikan kata sandi' : 'Lihat kata sandi'}
              className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]"
            >
              {showPassword ? (
                <EyeOff className="h-4 w-4" aria-hidden="true" />
              ) : (
                <Eye className="h-4 w-4" aria-hidden="true" />
              )}
            </button>
          </div>
          {mode === 'register' && (
            <p className="mt-1.5 pl-0.5 text-[12px] text-[var(--kf-text-secondary)]">
              Minimal 8 karakter dengan kombinasi huruf dan angka.
            </p>
          )}
        </div>

        {errorMessage && (
          <div className="pt-1">
            <ErrorBanner message={errorMessage} />
          </div>
        )}

        <div className="pt-2">
          <button
            type="submit"
            disabled={isSubmitting}
            className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
          >
            {isSubmitting
              ? 'Memproses...'
              : mode === 'login'
                ? 'Masuk Sekarang'
                : 'Daftar Sekarang'}
          </button>
        </div>

        <p className="pt-1 text-center text-[13px] text-[var(--kf-text-secondary)]">
          {mode === 'login' ? 'Belum punya akun?' : 'Sudah punya akun?'}{' '}
          <button
            type="button"
            onClick={() => switchMode(mode === 'login' ? 'register' : 'login')}
            className="font-semibold text-[var(--kf-text-primary)] underline underline-offset-2"
          >
            {mode === 'login' ? 'Daftar di sini' : 'Masuk di sini'}
          </button>
        </p>
      </form>
    </BottomSheet>
  );
}
