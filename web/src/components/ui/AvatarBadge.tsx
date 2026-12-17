import { useState } from 'react';

interface AvatarBadgeProps {
  name: string;
  avatarUrl?: string | null;
  size?: number;
}

function getInitials(name: string): string {
  const parts = name
    .trim()
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part.charAt(0).toUpperCase());
  return parts.length > 0 ? parts.join('') : 'KF';
}

function isSafeAvatarUrl(raw: string | null | undefined): raw is string {
  if (!raw) return false;
  const trimmed = raw.trim();
  if (!trimmed) return false;
  return trimmed.startsWith('https://') || /^data:image\/(jpeg|jpg|png|webp);base64,/i.test(trimmed);
}

export function AvatarBadge({ name, avatarUrl, size = 40 }: AvatarBadgeProps) {
  const [imageFailed, setImageFailed] = useState(false);
  const showImage = isSafeAvatarUrl(avatarUrl) && !imageFailed;
  const initials = getInitials(name);

  return (
    <div
      className="relative shrink-0 overflow-hidden rounded-full border border-[var(--kf-border-subtle)]"
      style={{
        width: size,
        height: size,
        background:
          'linear-gradient(135deg, var(--kf-surface-dark-start) 0%, var(--kf-surface-dark-end) 100%)',
      }}
    >
      {showImage ? (
        <img
          src={avatarUrl}
          alt={`Foto profil ${name}`}
          width={size}
          height={size}
          onError={() => setImageFailed(true)}
          className="h-full w-full object-cover"
        />
      ) : (
        <div
          className="flex h-full w-full items-center justify-center font-bold text-white"
          style={{ fontSize: Math.max(12, Math.round(size * 0.36)) }}
          aria-hidden="true"
        >
          {initials}
        </div>
      )}
    </div>
  );
}
