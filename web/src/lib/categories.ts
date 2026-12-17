import {
  ArrowDownLeft,
  ArrowLeftRight,
  Banknote,
  Car,
  CreditCard,
  Gamepad2,
  Home,
  MoreHorizontal,
  PiggyBank,
  PlusCircle,
  ShieldCheck,
  ShoppingBag,
  Users,
  Utensils,
  Wifi,
  Zap,
  type LucideIcon,
} from 'lucide-react';
import type { TransactionType } from './types';

const ICON_BY_NAME: Record<string, LucideIcon> = {
  'fork.knife': Utensils,
  'car.fill': Car,
  'bag.fill': ShoppingBag,
  'gamecontroller.fill': Gamepad2,
  'ellipsis.circle.fill': MoreHorizontal,
  'house.fill': Home,
  'bolt.fill': Zap,
  wifi: Wifi,
  'creditcard.fill': CreditCard,
  banknote: Banknote,
  'banknote.fill': Banknote,
  'tray.full.fill': PiggyBank,
  'shield.lefthalf.filled': ShieldCheck,
  'plus.circle.fill': PlusCircle,
};

export function resolveCategoryIcon(iconName: string | null | undefined, txType?: TransactionType): LucideIcon {
  if (iconName && ICON_BY_NAME[iconName]) {
    return ICON_BY_NAME[iconName];
  }
  switch (txType) {
    case 'income':
      return ArrowDownLeft;
    case 'transfer':
      return ArrowLeftRight;
    case 'group_split':
      return Users;
    case 'expense':
    default:
      return ShoppingBag;
  }
}

export function transactionTypeLabel(type: TransactionType): string {
  switch (type) {
    case 'income':
      return 'Pemasukan';
    case 'expense':
      return 'Pengeluaran';
    case 'transfer':
      return 'Transfer';
    case 'group_split':
      return 'Patungan Kos';
  }
}
