import { useEffect, useState } from 'react';
import { Check, Copy, Download, Share2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { buildGroupInviteUrl, generateInviteQrDataUrl } from '../../lib/qr';
import type { GroupDTO } from '../../lib/types';

interface GroupQrInviteSheetProps {
  open: boolean;
  group: GroupDTO;
  onClose: () => void;
}

export function GroupQrInviteSheet({ open, group, onClose }: GroupQrInviteSheetProps) {
  const [qrDataUrl, setQrDataUrl] = useState<string | null>(null);
  const [qrError, setQrError] = useState<string | null>(null);
  const [copiedState, setCopiedState] = useState<'link' | 'code' | 'share' | null>(null);

  const inviteUrl = buildGroupInviteUrl(group.inviteCode);

  useEffect(() => {
    if (!open) return;
    let cancelled = false;
    setQrError(null);
    setCopiedState(null);

    generateInviteQrDataUrl(group.inviteCode, 512)
      .then((url) => {
        if (!cancelled) {
          setQrDataUrl(url);
        }
      })
      .catch(() => {
        if (!cancelled) {
          setQrError('Gagal membuat gambar QR undangan.');
        }
      });

    return () => {
      cancelled = true;
    };
  }, [open, group.inviteCode]);

  const copyText = async (text: string, type: 'link' | 'code' | 'share') => {
    try {
      await navigator.clipboard.writeText(text);
      setCopiedState(type);
      window.setTimeout(() => setCopiedState(null), 2000);
    } catch {
      setQrError('Gagal menyalin ke clipboard.');
    }
  };

  const handleShare = async () => {
    const shareText = `Gabung ke grup patungan kos "${group.name}" di KosFlow! Kode: ${group.inviteCode}`;
    if (typeof navigator !== 'undefined' && typeof navigator.share === 'function') {
      try {
        await navigator.share({
          title: `Undangan Grup ${group.name}`,
          text: shareText,
          url: inviteUrl,
        });
        return;
      } catch (err) {
        if (err instanceof DOMException && err.name === 'AbortError') {
          return;
        }
      }
    }
    await copyText(`${shareText}\n${inviteUrl}`, 'share');
  };

  const handleDownloadPng = () => {
    if (!qrDataUrl) return;
    const link = document.createElement('a');
    link.href = qrDataUrl;
    link.download = `kosflow-qr-${group.inviteCode}.png`;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title="QR Undangan Grup"
      subtitle={`Teman kos dapat scan QR ini atau buka tautan langsung untuk gabung ${group.name}.`}
    >
      <div className="space-y-4">
        <div className="kf-card flex flex-col items-center rounded-[26px] p-5 text-center">
          <div className="flex h-[220px] w-[220px] items-center justify-center rounded-2xl bg-white p-3 shadow-sm">
            {qrDataUrl ? (
              <img
                src={qrDataUrl}
                alt={`Kode QR undangan grup ${group.name}`}
                width={196}
                height={196}
                className="h-[196px] w-[196px]"
              />
            ) : (
              <div className="h-[196px] w-[196px] animate-pulse rounded-xl bg-[#F4F4F6]" />
            )}
          </div>

          <p className="mt-4 text-[12px] font-medium text-[var(--kf-text-secondary)]">
            Kode Undangan
          </p>
          <p className="kf-tabular mt-1 font-mono text-[28px] font-bold tracking-[0.22em] text-[var(--kf-text-primary)]">
            {group.inviteCode}
          </p>
          <p className="mt-1.5 max-w-[290px] truncate text-[12px] text-[var(--kf-text-secondary)]">
            {inviteUrl}
          </p>
        </div>

        {qrError && <ErrorBanner message={qrError} />}

        <div className="grid grid-cols-2 gap-2.5">
          <button
            type="button"
            onClick={() => void copyText(inviteUrl, 'link')}
            className="kf-card flex min-h-[48px] items-center justify-center gap-2 rounded-2xl px-3 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            {copiedState === 'link' ? (
              <>
                <Check className="h-4 w-4 text-[var(--kf-success-text)]" aria-hidden="true" />
                <span>Link Tersalin</span>
              </>
            ) : (
              <>
                <Copy className="h-4 w-4" aria-hidden="true" />
                <span>Salin Link</span>
              </>
            )}
          </button>

          <button
            type="button"
            onClick={() => void copyText(group.inviteCode, 'code')}
            className="kf-card flex min-h-[48px] items-center justify-center gap-2 rounded-2xl px-3 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
          >
            {copiedState === 'code' ? (
              <>
                <Check className="h-4 w-4 text-[var(--kf-success-text)]" aria-hidden="true" />
                <span>Kode Tersalin</span>
              </>
            ) : (
              <>
                <Copy className="h-4 w-4" aria-hidden="true" />
                <span>Salin Kode</span>
              </>
            )}
          </button>

          <button
            type="button"
            onClick={() => void handleShare()}
            className="flex min-h-[48px] items-center justify-center gap-2 rounded-2xl bg-[#006BE6] px-3 text-[13.5px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-95"
          >
            <Share2 className="h-4 w-4" aria-hidden="true" />
            <span>{copiedState === 'share' ? 'Pesan Tersalin' : 'Bagikan'}</span>
          </button>

          <button
            type="button"
            disabled={!qrDataUrl}
            onClick={handleDownloadPng}
            className="kf-card flex min-h-[48px] items-center justify-center gap-2 rounded-2xl px-3 text-[13.5px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95 disabled:opacity-60"
          >
            <Download className="h-4 w-4" aria-hidden="true" />
            <span>Simpan PNG</span>
          </button>
        </div>
      </div>
    </BottomSheet>
  );
}
