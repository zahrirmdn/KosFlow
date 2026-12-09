const FORMULA_PREFIXES = ['=', '+', '-', '@', '\t', '\r'];

/**
 * Sanitizes a single CSV cell against spreadsheet formula injection (=, +, -, @, tab, CR)
 * and applies RFC 4180 CSV quoting when required.
 */
export function sanitizeCsvCell(rawValue: string | number | null | undefined): string {
  if (rawValue === null || rawValue === undefined) {
    return '';
  }

  let str = String(rawValue);
  if (str.length > 0 && FORMULA_PREFIXES.includes(str[0]!)) {
    str = `'${str}`;
  }

  if (/[",\n\r]/.test(str)) {
    return `"${str.replace(/"/g, '""')}"`;
  }
  return str;
}

export interface ExportTransactionCsvRow {
  date: string;
  type: string;
  category: string;
  wallet: string;
  totalAmountIdr: number;
  personalShareIdr: number;
  note: string | null;
}

export function formatTransactionsCsv(rows: ExportTransactionCsvRow[]): string {
  const header = 'date,type,category,wallet,total_amount_idr,personal_share_idr,note';
  const lines = rows.map((row) =>
    [
      sanitizeCsvCell(row.date),
      sanitizeCsvCell(row.type),
      sanitizeCsvCell(row.category),
      sanitizeCsvCell(row.wallet),
      String(row.totalAmountIdr),
      String(row.personalShareIdr),
      sanitizeCsvCell(row.note ?? ''),
    ].join(',')
  );

  return [header, ...lines].join('\n');
}
