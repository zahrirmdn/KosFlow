import { useCallback, useEffect, useId, useRef, useState, type ChangeEvent, type FormEvent } from 'react';
import type { Html5Qrcode } from 'html5-qrcode';
import { Camera, ImagePlus, Ticket, X } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { extractInviteCode } from '../../lib/qr';
import type { GroupDTO } from '../../lib/types';

interface JoinGroupSheetProps {
  open: boolean;
  initialCode?: string | null;
  defaultDisplayName?: string;
  onClose: () => void;
  onJoined: (group: GroupDTO) => void;
}

export function JoinGroupSheet({
  open,
  initialCode,
  defaultDisplayName = '',
  onClose,
  onJoined,
}: JoinGroupSheetProps) {
  const [inviteCode, setInviteCode] = useState('');
  const [displayName, setDisplayName] = useState(defaultDisplayName);
  const [scannerOpen, setScannerOpen] = useState(false);
  const [scannerError, setScannerError] = useState<string | null>(null);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const codeInputId = useId();
  const displayNameId = useId();
  const qrRegionId = useId().replace(/:/g, '_');
  const galleryInputRef = useRef<HTMLInputElement | null>(null);
  const scannerRef = useRef<Html5Qrcode | null>(null);

  const stopCameraScanner = useCallback(async () => {
    const instance = scannerRef.current;
    scannerRef.current = null;
    if (!instance) return;
    try {
      if (instance.isScanning) {
        await instance.stop();
      }
    } catch {
      // Ignore stop errors if already stopped
    }
    try {
      instance.clear();
    } catch {
      // Ignore clear errors
    }
  }, []);

  useEffect(() => {
    if (!open) {
      setScannerOpen(false);
      void stopCameraScanner();
      return;
    }

    setInviteCode(initialCode ? extractInviteCode(initialCode) ?? initialCode.toUpperCase().slice(0, 6) : '');
    setDisplayName(defaultDisplayName);
    setErrorMessage(null);
    setScannerError(null);
    setScannerOpen(false);
  }, [open, initialCode, defaultDisplayName, stopCameraScanner]);

  useEffect(() => {
    if (!open || !scannerOpen) {
      void stopCameraScanner();
      return;
    }

    let cancelled = false;
    const regionEl = document.getElementById(qrRegionId);
    if (!regionEl) return;

    setScannerError(null);

    void (async () => {
      try {
        const { Html5Qrcode: Html5QrcodeCtor } = await import('html5-qrcode');
        if (cancelled) return;
        const scanner = new Html5QrcodeCtor(qrRegionId, false);
        scannerRef.current = scanner;

        await scanner.start(
          { facingMode: 'environment' },
          { fps: 10, qrbox: { width: 220, height: 220 } },
          (decodedText) => {
            const parsed = extractInviteCode(decodedText);
            if (parsed) {
              setInviteCode(parsed);
              setScannerError(null);
              setErrorMessage(null);
              setScannerOpen(false);
            } else {
              setScannerError('QR tidak berisi kode undangan KosFlow yang valid.');
            }
          },
          () => {
            // Per-frame scan miss; keep scanning silently
          }
        );
      } catch {
        if (!cancelled) {
          setScannerError(
            'Kamera tidak dapat diakses. Izinkan akses kamera di browser atau pilih gambar QR dari galeri.'
          );
        }
      }
    })();

    return () => {
      cancelled = true;
      void stopCameraScanner();
    };
  }, [open, scannerOpen, qrRegionId, stopCameraScanner]);

  const handleScanGalleryQr = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;

    setErrorMessage(null);
    setScannerError(null);
    await stopCameraScanner();
    setScannerOpen(false);

    const { Html5Qrcode: Html5QrcodeCtor } = await import('html5-qrcode');
    const fileScanner = new Html5QrcodeCtor(`${qrRegionId}_file`, false);
    try {
      const decodedText = await fileScanner.scanFile(file, true);
      const parsed = extractInviteCode(decodedText);
      if (parsed) {
        setInviteCode(parsed);
      } else {
        setErrorMessage('QR pada gambar tidak berisi kode undangan KosFlow 6 karakter.');
      }
    } catch {
      setErrorMessage('QR code tidak terbaca dari gambar tersebut. Pastikan gambar jelas.');
    } finally {
      try {
        fileScanner.clear();
      } catch {
        // Ignore cleanup failure
      }
    }
  };

  const handleCodeInputChange = (raw: string) => {
    if (raw.includes('://') || raw.includes('code=')) {
      const extracted = extractInviteCode(raw);
      if (extracted) {
        setInviteCode(extracted);
        return;
      }
    }
    const cleaned = raw.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6);
    setInviteCode(cleaned);
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    const cleaned = inviteCode.trim().toUpperCase();
    if (cleaned.length !== 6) {
      setErrorMessage('Masukkan kode undangan tepat 6 karakter.');
      return;
    }

    setIsSubmitting(true);
    try {
      const res = await kosFlowApi.joinGroup({
        inviteCode: cleaned,
        displayName: displayName.trim() || undefined,
      });
      await stopCameraScanner();
      onClose();
      onJoined(res.group);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal bergabung ke grup.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={() => {
        void stopCameraScanner();
        onClose();
      }}
      title="Gabung Grup Kos"
      subtitle="Masukkan kode 6 karakter atau pindai QR undangan dari teman kos."
      footer={
        <button
          type="submit"
          form="join-group-form"
          disabled={isSubmitting || inviteCode.trim().length !== 6}
          className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
        >
          {isSubmitting ? 'Memproses...' : 'Gabung Grup'}
        </button>
      }
    >
      <input
        ref={galleryInputRef}
        type="file"
        accept="image/*"
        onChange={(e) => void handleScanGalleryQr(e)}
        className="hidden"
      />
      <div id={`${qrRegionId}_file`} className="hidden" aria-hidden="true" />

      <form id="join-group-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        {/* QR Scan Buttons */}
        <div className="grid grid-cols-2 gap-2.5">
          <button
            type="button"
            onClick={() => setScannerOpen((prev) => !prev)}
            className={`flex min-h-[48px] items-center justify-center gap-2 rounded-2xl border px-3 text-[13.5px] font-semibold transition-colors ${
              scannerOpen
                ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-accent-text)]'
                : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
            }`}
          >
            {scannerOpen ? (
              <>
                <X className="h-4 w-4" aria-hidden="true" />
                <span>Tutup Kamera</span>
              </>
            ) : (
              <>
                <Camera className="h-4 w-4" aria-hidden="true" />
                <span>Scan QR Kamera</span>
              </>
            )}
          </button>

          <button
            type="button"
            onClick={() => galleryInputRef.current?.click()}
            className="kf-card flex min-h-[48px] items-center justify-center gap-2 rounded-2xl px-3 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            <ImagePlus className="h-4 w-4" aria-hidden="true" />
            <span>QR dari Galeri</span>
          </button>
        </div>

        {/* Live Camera Viewfinder */}
        {scannerOpen && (
          <div className="kf-card overflow-hidden rounded-[22px] p-3">
            <div
              id={qrRegionId}
              className="min-h-[240px] w-full overflow-hidden rounded-2xl bg-[#141418]"
            />
            {scannerError && (
              <div className="mt-2.5">
                <ErrorBanner message={scannerError} />
              </div>
            )}
          </div>
        )}

        {/* Manual Code Input */}
        <div>
          <label
            htmlFor={codeInputId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Kode Undangan (6 Karakter)
          </label>
          <div className="kf-card flex h-14 items-center gap-2.5 rounded-[16px] px-3.5 focus-within:border-[#0A84FF] focus-within:ring-2 focus-within:ring-[#0A84FF]/25">
            <Ticket className="h-4 w-4 shrink-0 text-[var(--kf-text-secondary)]" aria-hidden="true" />
            <input
              id={codeInputId}
              type="text"
              autoCapitalize="characters"
              autoCorrect="off"
              value={inviteCode}
              onChange={(e) => handleCodeInputChange(e.target.value)}
              placeholder="Contoh: DVDTZ2"
              className="kf-tabular w-full bg-transparent font-mono text-[18px] font-bold tracking-[0.18em] text-[var(--kf-text-primary)] placeholder:font-sans placeholder:text-[14px] placeholder:font-normal placeholder:tracking-normal placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
            />
          </div>
        </div>

        <div>
          <label
            htmlFor={displayNameId}
            className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
          >
            Nama Tampilan Anda di Grup (Opsional)
          </label>
          <input
            id={displayNameId}
            type="text"
            maxLength={60}
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            placeholder="Nama panggilan di grup"
            className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
          />
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
