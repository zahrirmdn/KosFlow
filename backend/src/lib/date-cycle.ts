export interface BillingCycleRange {
  periodMonth: string;
  paydayDay: number;
  start: Date;
  end: Date;
}

export function daysInCalendarMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

export function getTodayWibParts(now: Date = new Date()): {
  year: number;
  month: number;
  day: number;
  monthKey: string;
} {
  const wibIso = new Date(now.getTime() + 7 * 60 * 60 * 1000).toISOString();
  const year = Number(wibIso.slice(0, 4));
  const month = Number(wibIso.slice(5, 7));
  const day = Number(wibIso.slice(8, 10));
  return {
    year,
    month,
    day,
    monthKey: wibIso.slice(0, 7),
  };
}

export function shiftYearMonth(
  year: number,
  month: number,
  deltaMonths: number
): { year: number; month: number; monthKey: string } {
  const totalMonths = year * 12 + (month - 1) + deltaMonths;
  const nextYear = Math.floor(totalMonths / 12);
  const nextMonth = (totalMonths % 12) + 1;
  return {
    year: nextYear,
    month: nextMonth,
    monthKey: `${String(nextYear).padStart(4, '0')}-${String(nextMonth).padStart(2, '0')}`,
  };
}

/**
 * Resolves the active billing cycle `YYYY-MM` for `now` (WIB) given `paydayDay`.
 * Example: if `paydayDay = 25` and today is 10 Dec 2026, the active cycle started
 * on 25 Nov 2026 (`2026-11`), whereas on 26 Dec 2026 it is `2026-12`.
 */
export function resolveCurrentCycleMonthKey(
  paydayDay: number = 1,
  now: Date = new Date()
): string {
  const clampedPayday = Math.min(Math.max(Math.trunc(paydayDay), 1), 28);
  const today = getTodayWibParts(now);
  if (today.day < clampedPayday) {
    return shiftYearMonth(today.year, today.month, -1).monthKey;
  }
  return today.monthKey;
}

/**
 * Computes `[start, end)` in WIB (+07:00) for a billing cycle identified by `monthKey` (`YYYY-MM`)
 * and `paydayDay` (`1..28` normal, clamped safely against `daysInCalendarMonth` for edge inputs).
 */
export function getBillingCycleRange(
  monthKey?: string,
  paydayDay: number = 1,
  now: Date = new Date()
): BillingCycleRange {
  const safePayday = Math.max(1, Math.min(Math.trunc(paydayDay), 31));
  const periodMonth = monthKey ?? resolveCurrentCycleMonthKey(safePayday, now);

  const [yearStr, monthStr] = periodMonth.split('-');
  const year = Number(yearStr);
  const month = Number(monthStr);

  const startDay = Math.min(safePayday, daysInCalendarMonth(year, month));
  const next = shiftYearMonth(year, month, 1);
  const endDay = Math.min(safePayday, daysInCalendarMonth(next.year, next.month));

  const startStr = `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(startDay).padStart(2, '0')}T00:00:00+07:00`;
  const endStr = `${next.monthKey}-${String(endDay).padStart(2, '0')}T00:00:00+07:00`;

  return {
    periodMonth,
    paydayDay: safePayday,
    start: new Date(startStr),
    end: new Date(endStr),
  };
}
