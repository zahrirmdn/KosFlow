export interface ParsedPaymentAccount {
  rawText: string | null;
  bankName: string | null;
  accountNumber: string | null;
  accountHolder: string | null;
}

export function parsePaymentAccountInfo(
  rawInput: string | null | undefined
): ParsedPaymentAccount {
  const rawText = rawInput?.trim() ?? '';
  if (!rawText) {
    return {
      rawText: null,
      bankName: null,
      accountNumber: null,
      accountHolder: null,
    };
  }

  let accountHolder: string | null = null;
  let beforeHolder = rawText;

  const holderMatch = rawText.match(/(?:^|\s)(?:a\.?\s*n\.?|a\/n)\s+(.+)$/i);
  if (holderMatch && holderMatch[1]) {
    accountHolder = holderMatch[1].trim() || null;
    beforeHolder = rawText.slice(0, holderMatch.index ?? rawText.length).trim();
  }

  let accountNumber: string | null = null;
  let bankName: string | null = null;

  const digitsMatch = beforeHolder.match(/(\d[\d\s-]{4,}\d)/);
  if (digitsMatch && digitsMatch[1]) {
    accountNumber = digitsMatch[1].replace(/[\s-]+/g, '');
    const prefix = beforeHolder.slice(0, digitsMatch.index ?? 0).trim();
    const suffix = beforeHolder
      .slice((digitsMatch.index ?? 0) + digitsMatch[0].length)
      .trim();
    const combinedBank = [prefix, suffix].filter(Boolean).join(' ').trim();
    bankName = combinedBank.length > 0 ? combinedBank : null;
  } else {
    bankName = beforeHolder.length > 0 ? beforeHolder : null;
  }

  return {
    rawText,
    bankName,
    accountNumber,
    accountHolder,
  };
}
