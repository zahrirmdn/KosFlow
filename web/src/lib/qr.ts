import QRCode from 'qrcode';

export function buildGroupInviteUrl(inviteCode: string): string {
  const code = inviteCode.trim().toUpperCase();
  const origin =
    typeof window !== 'undefined' && window.location?.origin
      ? window.location.origin
      : 'https://kosflow.vercel.app';
  return `${origin}/join?code=${encodeURIComponent(code)}`;
}

export async function generateInviteQrDataUrl(
  inviteCode: string,
  size = 512
): Promise<string> {
  const url = buildGroupInviteUrl(inviteCode);
  return QRCode.toDataURL(url, {
    width: size,
    margin: 2,
    errorCorrectionLevel: 'M',
    color: {
      dark: '#111113',
      light: '#FFFFFF',
    },
  });
}

/**
 * Extracts a 6-character KosFlow invite code from:
 * - Web URLs: https://domain.com/join?code=DVDTZ2
 * - App deep links: kosflow://join?code=DVDTZ2
 * - Plain text codes: dvdtz2 / "DVDTZ2"
 */
export function extractInviteCode(raw: string): string | null {
  const trimmed = raw.trim();
  if (!trimmed) return null;

  // 1. Query param `?code=XXXXXX` (covers https:// and kosflow://)
  const queryMatch = /[?&]code=([A-Za-z0-9]{6})\b/i.exec(trimmed);
  if (queryMatch?.[1]) {
    return queryMatch[1].toUpperCase();
  }

  // 2. Try parsing as URL
  try {
    const parsed = new URL(trimmed);
    const paramCode = parsed.searchParams.get('code');
    if (paramCode) {
      const cleaned = paramCode.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
      if (cleaned.length === 6) return cleaned;
    }
    const lastSegment = parsed.pathname.split('/').filter(Boolean).pop();
    if (lastSegment) {
      const cleaned = lastSegment.trim().toUpperCase().replace(/[^A-Z0-9]/g, '');
      if (cleaned.length === 6) return cleaned;
    }
  } catch {
    // Not a full URL; fall through
  }

  // 3. Plain 6-character code anywhere in short text
  const plainAlnum = trimmed.toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (plainAlnum.length === 6) {
    return plainAlnum;
  }

  const tokenMatch = /\b([A-HJ-NP-Z2-9]{6}|[A-Z0-9]{6})\b/i.exec(trimmed);
  if (tokenMatch?.[1]) {
    return tokenMatch[1].toUpperCase();
  }

  return null;
}
