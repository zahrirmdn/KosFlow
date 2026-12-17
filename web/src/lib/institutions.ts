import type { WalletDTO, WalletType } from './types';

export interface WalletInstitution {
  code: string;
  displayName: string;
  shortMark: string;
  walletType: WalletType;
  gradientStart: string;
  gradientEnd: string;
  accentColor: string;
  isLightSurface: boolean;
  isCustomFallback?: boolean;
}

export const CUSTOM_BANK_CODE = 'bank_other';
export const CUSTOM_EWALLET_CODE = 'ewallet_other';
export const CASH_CODE = 'cash';

export const INDONESIAN_BANKS: WalletInstitution[] = [
  {
    code: 'bca',
    displayName: 'BCA',
    shortMark: 'BCA',
    walletType: 'bank',
    gradientStart: '#E6F1FC',
    gradientEnd: '#C8DFF8',
    accentColor: '#00529C',
    isLightSurface: true,
  },
  {
    code: 'mandiri',
    displayName: 'Mandiri',
    shortMark: 'MDR',
    walletType: 'bank',
    gradientStart: '#ECF3FB',
    gradientEnd: '#D3E2F4',
    accentColor: '#003D79',
    isLightSurface: true,
  },
  {
    code: 'bni',
    displayName: 'BNI',
    shortMark: 'BNI',
    walletType: 'bank',
    gradientStart: '#EEF7F8',
    gradientEnd: '#D4ECEE',
    accentColor: '#C2410C',
    isLightSurface: true,
  },
  {
    code: 'bri',
    displayName: 'BRI',
    shortMark: 'BRI',
    walletType: 'bank',
    gradientStart: '#EAF3FD',
    gradientEnd: '#CEE1F9',
    accentColor: '#00529B',
    isLightSurface: true,
  },
  {
    code: 'bsi',
    displayName: 'BSI',
    shortMark: 'BSI',
    walletType: 'bank',
    gradientStart: '#E6F8F7',
    gradientEnd: '#C9EEEB',
    accentColor: '#0F766E',
    isLightSurface: true,
  },
  {
    code: 'cimb',
    displayName: 'CIMB Niaga',
    shortMark: 'CIMB',
    walletType: 'bank',
    gradientStart: '#FCEEEF',
    gradientEnd: '#F4D5D8',
    accentColor: '#991B1B',
    isLightSurface: true,
  },
  {
    code: 'danamon',
    displayName: 'Bank Danamon',
    shortMark: 'BDMN',
    walletType: 'bank',
    gradientStart: '#FFF9E5',
    gradientEnd: '#FCEEC2',
    accentColor: '#046A38',
    isLightSurface: true,
  },
  {
    code: 'permata',
    displayName: 'Permata',
    shortMark: 'PRM',
    walletType: 'bank',
    gradientStart: '#EEF3FB',
    gradientEnd: '#D7E3F5',
    accentColor: '#0052CC',
    isLightSurface: true,
  },
  {
    code: 'btn',
    displayName: 'BTN',
    shortMark: 'BTN',
    walletType: 'bank',
    gradientStart: '#EEF4FA',
    gradientEnd: '#D6E4F3',
    accentColor: '#1D4ED8',
    isLightSurface: true,
  },
  {
    code: 'jago',
    displayName: 'Bank Jago',
    shortMark: 'JAGO',
    walletType: 'bank',
    gradientStart: '#FEF5D1',
    gradientEnd: '#FDE696',
    accentColor: '#111318',
    isLightSurface: true,
  },
  {
    code: 'seabank',
    displayName: 'SeaBank',
    shortMark: 'SEA',
    walletType: 'bank',
    gradientStart: '#FFF2E6',
    gradientEnd: '#FFE0C7',
    accentColor: '#C2410C',
    isLightSurface: true,
  },
  {
    code: 'blu',
    displayName: 'Blu by BCA Digital',
    shortMark: 'blu',
    walletType: 'bank',
    gradientStart: '#E6FAFC',
    gradientEnd: '#C8F0F6',
    accentColor: '#0369A1',
    isLightSurface: true,
  },
  {
    code: 'neobank',
    displayName: 'Bank Neo Commerce',
    shortMark: 'BNC',
    walletType: 'bank',
    gradientStart: '#FEFCE8',
    gradientEnd: '#FDE98D',
    accentColor: '#1F2937',
    isLightSurface: true,
  },
  {
    code: 'allobank',
    displayName: 'Allo Bank',
    shortMark: 'ALLO',
    walletType: 'bank',
    gradientStart: '#F3EFFD',
    gradientEnd: '#E2D7F9',
    accentColor: '#4338CA',
    isLightSurface: true,
  },
  {
    code: 'jenius',
    displayName: 'Jenius',
    shortMark: 'JNS',
    walletType: 'bank',
    gradientStart: '#E7F6FE',
    gradientEnd: '#C9EBFC',
    accentColor: '#0369A1',
    isLightSurface: true,
  },
  {
    code: 'krom',
    displayName: 'Krom',
    shortMark: 'KROM',
    walletType: 'bank',
    gradientStart: '#EAFBF2',
    gradientEnd: '#CDF5E0',
    accentColor: '#047857',
    isLightSurface: true,
  },
];

export const OTHER_BANK_INSTITUTION: WalletInstitution = {
  code: CUSTOM_BANK_CODE,
  displayName: 'Bank Lainnya',
  shortMark: 'BANK',
  walletType: 'bank',
  gradientStart: '#334155',
  gradientEnd: '#1E293B',
  accentColor: '#94A3B8',
  isLightSurface: false,
  isCustomFallback: true,
};

export const INDONESIAN_EWALLETS: WalletInstitution[] = [
  {
    code: 'gopay',
    displayName: 'GoPay',
    shortMark: 'GP',
    walletType: 'ewallet',
    gradientStart: '#E6F9FD',
    gradientEnd: '#C8EFF7',
    accentColor: '#0E7490',
    isLightSurface: true,
  },
  {
    code: 'ovo',
    displayName: 'OVO',
    shortMark: 'OVO',
    walletType: 'ewallet',
    gradientStart: '#F2EDFC',
    gradientEnd: '#DFD3F6',
    accentColor: '#4C3494',
    isLightSurface: true,
  },
  {
    code: 'dana',
    displayName: 'DANA',
    shortMark: 'DANA',
    walletType: 'ewallet',
    gradientStart: '#E8F4FE',
    gradientEnd: '#CBE6FC',
    accentColor: '#0369A1',
    isLightSurface: true,
  },
  {
    code: 'shopeepay',
    displayName: 'ShopeePay',
    shortMark: 'SPay',
    walletType: 'ewallet',
    gradientStart: '#FEEFEB',
    gradientEnd: '#FCD9D0',
    accentColor: '#C2410C',
    isLightSurface: true,
  },
  {
    code: 'linkaja',
    displayName: 'LinkAja',
    shortMark: 'LA',
    walletType: 'ewallet',
    gradientStart: '#FEF0F0',
    gradientEnd: '#FAD7D7',
    accentColor: '#B91C1C',
    isLightSurface: true,
  },
];

export const OTHER_EWALLET_INSTITUTION: WalletInstitution = {
  code: CUSTOM_EWALLET_CODE,
  displayName: 'E-Wallet Lainnya',
  shortMark: 'EW',
  walletType: 'ewallet',
  gradientStart: '#2563EB',
  gradientEnd: '#1E3A8A',
  accentColor: '#93C5FD',
  isLightSurface: false,
  isCustomFallback: true,
};

export const CASH_INSTITUTION: WalletInstitution = {
  code: CASH_CODE,
  displayName: 'Tunai',
  shortMark: 'TUNAI',
  walletType: 'cash',
  gradientStart: '#15803D',
  gradientEnd: '#0F5132',
  accentColor: '#86EFAC',
  isLightSurface: false,
};

export const ALL_INSTITUTIONS: WalletInstitution[] = [
  ...INDONESIAN_BANKS,
  OTHER_BANK_INSTITUTION,
  ...INDONESIAN_EWALLETS,
  OTHER_EWALLET_INSTITUTION,
  CASH_INSTITUTION,
];

export function getInstitutionsByType(type: WalletType): WalletInstitution[] {
  switch (type) {
    case 'bank':
      return [...INDONESIAN_BANKS, OTHER_BANK_INSTITUTION];
    case 'ewallet':
      return [...INDONESIAN_EWALLETS, OTHER_EWALLET_INSTITUTION];
    case 'cash':
      return [CASH_INSTITUTION];
  }
}

export function findInstitutionByCode(code: string | null | undefined): WalletInstitution | null {
  if (!code) return null;
  const normalized = code.trim().toLowerCase();
  if (!normalized) return null;
  return ALL_INSTITUTIONS.find((item) => item.code === normalized) ?? null;
}

export function inferInstitutionFromWallet(name: string, type: WalletType): WalletInstitution {
  const lower = name.toLowerCase();
  if (type === 'cash') return CASH_INSTITUTION;

  if (type === 'bank') {
    if (lower.includes('bca digital') || lower.includes('blu')) return findInstitutionByCode('blu')!;
    if (lower.includes('bca')) return findInstitutionByCode('bca')!;
    if (lower.includes('mandiri')) return findInstitutionByCode('mandiri')!;
    if (lower.includes('bni')) return findInstitutionByCode('bni')!;
    if (lower.includes('bri')) return findInstitutionByCode('bri')!;
    if (lower.includes('bsi') || lower.includes('syariah')) return findInstitutionByCode('bsi')!;
    if (lower.includes('cimb') || lower.includes('niaga')) return findInstitutionByCode('cimb')!;
    if (lower.includes('danamon')) return findInstitutionByCode('danamon')!;
    if (lower.includes('permata')) return findInstitutionByCode('permata')!;
    if (lower.includes('btn')) return findInstitutionByCode('btn')!;
    if (lower.includes('jago')) return findInstitutionByCode('jago')!;
    if (lower.includes('seabank') || lower.includes('sea bank')) return findInstitutionByCode('seabank')!;
    if (lower.includes('neo') || lower.includes('bnc')) return findInstitutionByCode('neobank')!;
    if (lower.includes('allo')) return findInstitutionByCode('allobank')!;
    if (lower.includes('jenius') || lower.includes('btpn')) return findInstitutionByCode('jenius')!;
    if (lower.includes('krom')) return findInstitutionByCode('krom')!;
    return OTHER_BANK_INSTITUTION;
  }

  if (lower.includes('gopay')) return findInstitutionByCode('gopay')!;
  if (lower.includes('ovo')) return findInstitutionByCode('ovo')!;
  if (lower.includes('dana')) return findInstitutionByCode('dana')!;
  if (lower.includes('shopee')) return findInstitutionByCode('shopeepay')!;
  if (lower.includes('linkaja')) return findInstitutionByCode('linkaja')!;
  return OTHER_EWALLET_INSTITUTION;
}

export function resolveWalletInstitution(wallet: Pick<WalletDTO, 'institutionCode' | 'name' | 'type'>): WalletInstitution {
  return findInstitutionByCode(wallet.institutionCode) ?? inferInstitutionFromWallet(wallet.name, wallet.type);
}

export function walletTypeLabel(type: WalletType): string {
  switch (type) {
    case 'bank':
      return 'Bank';
    case 'ewallet':
      return 'E-Wallet';
    case 'cash':
      return 'Tunai';
  }
}
