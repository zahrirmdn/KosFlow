const idrNumberFormatter = new Intl.NumberFormat('id-ID', {
  maximumFractionDigits: 0,
});

const shortDateFormatter = new Intl.DateTimeFormat('id-ID', {
  day: 'numeric',
  month: 'short',
  year: 'numeric',
});

const monthYearFormatter = new Intl.DateTimeFormat('id-ID', {
  month: 'short',
  year: 'numeric',
});

const timeFormatter = new Intl.DateTimeFormat('id-ID', {
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
});

export function assertSafeIntIdr(value: number): number {
  if (!Number.isFinite(value)) return 0;
  const truncated = Math.trunc(value);
  if (!Number.isSafeInteger(truncated)) {
    throw new RangeError(`Nominal IDR melebihi batas integer aman: ${value}`);
  }
  return truncated;
}

export function formatRupiah(
  amountIdr: number,
  options?: { hidden?: boolean }
): string {
  if (options?.hidden) {
    return 'Rp ••••••';
  }
  const safeAmount = assertSafeIntIdr(amountIdr);
  const absFormatted = idrNumberFormatter.format(Math.abs(safeAmount));
  return safeAmount < 0 ? `-Rp${absFormatted}` : `Rp${absFormatted}`;
}

export function formatSignedRupiah(
  amountIdr: number,
  mode: 'positive' | 'negative' | 'auto' | 'none' = 'auto',
  options?: { hidden?: boolean }
): string {
  if (options?.hidden) {
    return 'Rp ••••••';
  }
  const safeAmount = assertSafeIntIdr(amountIdr);
  const absText = `Rp${idrNumberFormatter.format(Math.abs(safeAmount))}`;
  if (mode === 'none') return absText;
  if (mode === 'positive') return `+${absText}`;
  if (mode === 'negative') return `-${absText}`;
  if (safeAmount > 0) return `+${absText}`;
  if (safeAmount < 0) return `-${absText}`;
  return absText;
}

export function formatThousandsInput(raw: string, allowNegative = false): string {
  const isNegative = allowNegative && raw.trim().startsWith('-');
  const digits = raw.replace(/\D/g, '');
  if (!digits) return isNegative ? '-' : '';
  const parsed = Number.parseInt(digits, 10);
  if (!Number.isSafeInteger(parsed)) return '';
  const formatted = idrNumberFormatter.format(parsed);
  return isNegative ? `-${formatted}` : formatted;
}

export function parseRupiahInput(formatted: string, allowNegative = false): number {
  const isNegative = allowNegative && formatted.trim().startsWith('-');
  const digits = formatted.replace(/\D/g, '');
  if (!digits) return 0;
  const parsed = Number.parseInt(digits, 10);
  const safe = assertSafeIntIdr(parsed);
  return isNegative ? -safe : safe;
}

export function formatCardNumberMask(
  cardNumber: string | null | undefined,
  options?: { hidden?: boolean; fullWhenVisible?: boolean }
): string | null {
  if (!cardNumber) return null;
  const digits = cardNumber.replace(/\D/g, '');
  if (digits.length < 4) return null;
  const last4 = digits.slice(-4);
  if (options?.hidden || !options?.fullWhenVisible) {
    return `•••• ${last4}`;
  }
  return digits.replace(/(.{4})/g, '$1 ').trim();
}

export function parseIsoDate(isoString: string): Date | null {
  const date = new Date(isoString);
  return Number.isNaN(date.getTime()) ? null : date;
}

export function formatShortDateId(isoString: string): string {
  const date = parseIsoDate(isoString);
  return date ? shortDateFormatter.format(date) : '-';
}

export function formatTimeId(isoString: string): string {
  const date = parseIsoDate(isoString);
  return date ? timeFormatter.format(date).replace('.', ':') : '--:--';
}

export function formatSectionDateId(isoString: string): string {
  const date = parseIsoDate(isoString);
  if (!date) return '-';

  const now = new Date();
  const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const startOfTarget = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  const diffDays = Math.round(
    (startOfToday.getTime() - startOfTarget.getTime()) / (1000 * 60 * 60 * 24)
  );

  if (diffDays === 0) return 'Hari Ini';
  if (diffDays === 1) return 'Kemarin';
  return shortDateFormatter.format(date);
}

export function getDateGroupKey(isoString: string): string {
  const date = parseIsoDate(isoString);
  if (!date) return 'unknown';
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function getTodayDateInputValue(date: Date = new Date()): string {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, '0');
  const d = String(date.getDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

export function isoFromDateInput(dateInput: string): string {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(dateInput.trim());
  if (!match) {
    return new Date().toISOString();
  }
  const todayStr = getTodayDateInputValue();
  if (dateInput.trim() === todayStr) {
    return new Date().toISOString();
  }
  const year = Number(match[1]);
  const month = Number(match[2]) - 1;
  const day = Number(match[3]);
  const localNoon = new Date(year, month, day, 12, 0, 0, 0);
  return localNoon.toISOString();
}

export function formatPeriodMonthLabel(periodMonth: string): string {
  const match = /^(\d{4})-(\d{2})$/.exec(periodMonth);
  if (!match) return periodMonth;
  const year = Number(match[1]);
  const month = Number(match[2]) - 1;
  return monthYearFormatter.format(new Date(year, month, 1));
}
