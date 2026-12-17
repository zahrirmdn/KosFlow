import { formatRupiah } from './format';
import type { RecurringBillDTO } from './types';

function pad2(n: number): string {
  return String(n).padStart(2, '0');
}

function escapeIcsText(raw: string): string {
  return raw
    .replace(/\\/g, '\\\\')
    .replace(/;/g, '\\;')
    .replace(/,/g, '\\,')
    .replace(/\r?\n/g, '\\n');
}

function toIcsUtcStamp(date: Date): string {
  return (
    `${date.getUTCFullYear()}${pad2(date.getUTCMonth() + 1)}${pad2(date.getUTCDate())}` +
    `T${pad2(date.getUTCHours())}${pad2(date.getUTCMinutes())}${pad2(date.getUTCSeconds())}Z`
  );
}

function slugifyBillTitle(title: string): string {
  const slug = title
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return slug || 'tagihan';
}

/**
 * Resolves the next calendar due date (or target month's due date) clamped to the month's days,
 * plus the H-1 09:00 local reminder timestamp for VALARM.
 */
function resolveBillReminderDates(
  bill: Pick<RecurringBillDTO, 'dueDay'>,
  monthKey?: string
): { dueDate: Date; alarmDate: Date } {
  let year: number;
  let monthIndex: number;

  const match = monthKey ? /^(\d{4})-(\d{2})$/.exec(monthKey) : null;
  if (match) {
    year = Number(match[1]);
    monthIndex = Number(match[2]) - 1;
  } else {
    const now = new Date();
    year = now.getFullYear();
    monthIndex = now.getMonth();
  }

  const maxDayInMonth = new Date(year, monthIndex + 1, 0).getDate();
  const clampedDueDay = Math.min(Math.max(1, bill.dueDay), maxDayInMonth);
  const dueDate = new Date(year, monthIndex, clampedDueDay, 9, 0, 0, 0);

  // H-1 at 09:00 local time
  const alarmDate = new Date(year, monthIndex, clampedDueDay - 1, 9, 0, 0, 0);
  return { dueDate, alarmDate };
}

export function buildBillReminderIcs(
  bill: RecurringBillDTO,
  monthKey?: string
): string {
  const { dueDate, alarmDate } = resolveBillReminderDates(bill, monthKey);
  const dueDateYmd = `${dueDate.getFullYear()}${pad2(dueDate.getMonth() + 1)}${pad2(dueDate.getDate())}`;
  const nextDay = new Date(dueDate.getFullYear(), dueDate.getMonth(), dueDate.getDate() + 1);
  const nextDayYmd = `${nextDay.getFullYear()}${pad2(nextDay.getMonth() + 1)}${pad2(nextDay.getDate())}`;

  const nowStamp = toIcsUtcStamp(new Date());
  const alarmUtcStamp = toIcsUtcStamp(alarmDate);

  const amountText = formatRupiah(bill.amountIdr);
  const typeLabel = bill.billType === 'debt' ? 'Cicilan / Utang' : 'Tagihan Rutin';
  const summary = escapeIcsText(`Bayar ${bill.title} (${amountText})`);
  const description = escapeIcsText(
    `${typeLabel} KosFlow\nTagihan: ${bill.title}\nNominal: ${amountText}\nKategori: ${bill.categoryName}\nJatuh tempo setiap tanggal ${bill.dueDay}.`
  );

  const lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//KosFlow//Tagihan Rutin PWA//ID',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'BEGIN:VEVENT',
    `UID:kosflow-bill-${bill.id}-${dueDateYmd}@kosflow.app`,
    `DTSTAMP:${nowStamp}`,
    `DTSTART;VALUE=DATE:${dueDateYmd}`,
    `DTEND;VALUE=DATE:${nextDayYmd}`,
    `SUMMARY:${summary}`,
    `DESCRIPTION:${description}`,
    `RRULE:FREQ=MONTHLY;BYMONTHDAY=${Math.min(Math.max(1, bill.dueDay), 28)}`,
    'BEGIN:VALARM',
    'ACTION:DISPLAY',
    `DESCRIPTION:${summary}`,
    `TRIGGER;VALUE=DATE-TIME:${alarmUtcStamp}`,
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
  ];

  return `${lines.join('\r\n')}\r\n`;
}

export function downloadBillReminderIcs(
  bill: RecurringBillDTO,
  monthKey?: string
): void {
  const icsContent = buildBillReminderIcs(bill, monthKey);
  const blob = new Blob([icsContent], { type: 'text/calendar;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `kosflow-tagihan-${slugifyBillTitle(bill.title)}.ics`;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}
