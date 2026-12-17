const PIN_STORAGE_KEY = 'kosflow_pin_lock_v1';
const PIN_LAST_HIDDEN_AT_KEY = 'kosflow_pin_last_hidden_at';
export const PIN_LOCK_GRACE_MS = 30_000;

interface StoredPinRecord {
  saltHex: string;
  hashHex: string;
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function sha256Hex(input: string): Promise<string> {
  if (typeof crypto === 'undefined' || !crypto.subtle) {
    throw new Error('Browser tidak mendukung Web Crypto API untuk enkripsi PIN.');
  }
  const encoded = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest('SHA-256', encoded);
  return bytesToHex(new Uint8Array(digest));
}

function generateSaltHex(): string {
  const bytes = new Uint8Array(16);
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    crypto.getRandomValues(bytes);
  } else {
    for (let i = 0; i < bytes.length; i += 1) {
      bytes[i] = Math.floor(Math.random() * 256);
    }
  }
  return bytesToHex(bytes);
}

export function isPinEnabled(): boolean {
  try {
    const raw = window.localStorage.getItem(PIN_STORAGE_KEY);
    if (!raw) return false;
    const parsed = JSON.parse(raw) as Partial<StoredPinRecord>;
    return Boolean(parsed.saltHex && parsed.hashHex);
  } catch {
    return false;
  }
}

export async function savePinCode(pin: string): Promise<void> {
  if (!/^\d{6}$/.test(pin)) {
    throw new Error('PIN harus terdiri dari tepat 6 angka.');
  }
  const saltHex = generateSaltHex();
  const hashHex = await sha256Hex(`${saltHex}:${pin}`);
  const record: StoredPinRecord = { saltHex, hashHex };
  window.localStorage.setItem(PIN_STORAGE_KEY, JSON.stringify(record));
}

export async function verifyPinCode(pin: string): Promise<boolean> {
  if (!/^\d{6}$/.test(pin)) return false;
  try {
    const raw = window.localStorage.getItem(PIN_STORAGE_KEY);
    if (!raw) return false;
    const parsed = JSON.parse(raw) as Partial<StoredPinRecord>;
    if (!parsed.saltHex || !parsed.hashHex) return false;
    const candidateHash = await sha256Hex(`${parsed.saltHex}:${pin}`);
    return candidateHash === parsed.hashHex;
  } catch {
    return false;
  }
}

export function clearPinCode(): void {
  try {
    window.localStorage.removeItem(PIN_STORAGE_KEY);
    window.localStorage.removeItem(PIN_LAST_HIDDEN_AT_KEY);
  } catch {
    // Ignore storage removal errors
  }
}

export function recordAppBackgrounded(timestamp = Date.now()): void {
  try {
    window.localStorage.setItem(PIN_LAST_HIDDEN_AT_KEY, String(timestamp));
  } catch {
    // Ignore storage error
  }
}

export function shouldLockAfterBackground(now = Date.now()): boolean {
  if (!isPinEnabled()) return false;
  try {
    const raw = window.localStorage.getItem(PIN_LAST_HIDDEN_AT_KEY);
    if (!raw) return false;
    const hiddenAt = Number(raw);
    if (!Number.isFinite(hiddenAt) || hiddenAt <= 0) return false;
    return now - hiddenAt >= PIN_LOCK_GRACE_MS;
  } catch {
    return false;
  }
}

export function clearAppBackgroundTimestamp(): void {
  try {
    window.localStorage.removeItem(PIN_LAST_HIDDEN_AT_KEY);
  } catch {
    // Ignore storage error
  }
}
