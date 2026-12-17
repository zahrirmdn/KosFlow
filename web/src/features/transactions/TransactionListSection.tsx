import { resolveCategoryIcon, transactionTypeLabel } from '../../lib/categories';
import {
  formatRupiah,
  formatSectionDateId,
  formatTimeId,
  getDateGroupKey,
} from '../../lib/format';
import type { CategoryBudgetItem, TransactionDTO, WalletDTO } from '../../lib/types';

interface TransactionListSectionProps {
  transactions: TransactionDTO[];
  walletById: Map<string, WalletDTO>;
  categoryById: Map<string, CategoryBudgetItem>;
  isBalanceHidden: boolean;
  onSelectTransaction: (tx: TransactionDTO) => void;
}

interface GroupedTransactions {
  groupKey: string;
  label: string;
  items: TransactionDTO[];
}

export function TransactionListSection({
  transactions,
  walletById,
  categoryById,
  isBalanceHidden,
  onSelectTransaction,
}: TransactionListSectionProps) {
  const groups: GroupedTransactions[] = [];
  const groupIndexByKey = new Map<string, number>();

  for (const tx of transactions) {
    const key = getDateGroupKey(tx.occurredAt);
    const existingIdx = groupIndexByKey.get(key);
    if (existingIdx !== undefined) {
      groups[existingIdx]!.items.push(tx);
    } else {
      groupIndexByKey.set(key, groups.length);
      groups.push({
        groupKey: key,
        label: formatSectionDateId(tx.occurredAt),
        items: [tx],
      });
    }
  }

  return (
    <div className="space-y-4">
      {groups.map((group) => (
        <div key={group.groupKey} className="space-y-2">
          <div className="flex items-center gap-2.5 px-0.5">
            <span className="shrink-0 text-[12.5px] font-semibold text-[var(--kf-text-secondary)]">
              {group.label}
            </span>
            <div className="h-px flex-1 bg-[var(--kf-border-subtle)]" aria-hidden="true" />
          </div>

          <div className="kf-card divide-y divide-[var(--kf-border-subtle)] overflow-hidden rounded-[22px]">
            {group.items.map((tx) => {
              const category = tx.categoryId ? categoryById.get(tx.categoryId) : undefined;
              const sourceWallet = walletById.get(tx.walletId);
              const destWallet = tx.toWalletId ? walletById.get(tx.toWalletId) : undefined;
              const Icon = resolveCategoryIcon(category?.icon, tx.type);

              const title =
                tx.note?.trim() ||
                category?.categoryName ||
                transactionTypeLabel(tx.type);

              const walletSubtitle =
                tx.type === 'transfer' && destWallet
                  ? `${sourceWallet?.name ?? 'Dompet'} ke ${destWallet.name}`
                  : sourceWallet?.name ?? 'Dompet';

              const iconBadgeClass =
                tx.type === 'income'
                  ? 'bg-[#10B981]/12 text-[var(--kf-success-text)]'
                  : tx.type === 'transfer'
                    ? 'bg-[#0A84FF]/12 text-[var(--kf-accent-text)]'
                    : tx.type === 'group_split'
                      ? 'bg-[#F59E0B]/14 text-[var(--kf-warning-text)]'
                      : 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-primary)]';

              const amountText = isBalanceHidden
                ? 'Rp ••••••'
                : tx.type === 'income'
                  ? `+${formatRupiah(tx.totalAmountIdr)}`
                  : tx.type === 'transfer'
                    ? formatRupiah(tx.totalAmountIdr)
                    : `-${formatRupiah(tx.totalAmountIdr)}`;

              const amountClass =
                tx.type === 'income'
                  ? 'text-[var(--kf-success-text)]'
                  : tx.type === 'transfer'
                    ? 'text-[var(--kf-accent-text)]'
                    : 'text-[var(--kf-danger-text)]';

              return (
                <button
                  key={tx.id}
                  type="button"
                  onClick={() => onSelectTransaction(tx)}
                  className="flex min-h-[64px] w-full items-center gap-3 px-4 py-3 text-left transition-colors hover:bg-[var(--kf-bg-inset)]/60 active:bg-[var(--kf-bg-inset)]"
                >
                  <span
                    className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-full ${iconBadgeClass}`}
                    aria-hidden="true"
                  >
                    <Icon className="h-[18px] w-[18px]" strokeWidth={2.1} />
                  </span>

                  <div className="min-w-0 flex-1">
                    <p className="truncate text-[15px] font-semibold text-[var(--kf-text-primary)]">
                      {title}
                    </p>
                    <p className="mt-0.5 flex items-center gap-1.5 truncate text-[12.5px] text-[var(--kf-text-secondary)]">
                      <span className="truncate">{walletSubtitle}</span>
                      {tx.type === 'group_split' && (
                        <span className="shrink-0 rounded-full bg-[var(--kf-bg-inset)] px-1.5 py-0.5 text-[10.5px] font-semibold text-[var(--kf-text-secondary)]">
                          Patungan
                        </span>
                      )}
                    </p>
                  </div>

                  <div className="shrink-0 text-right">
                    <p className={`kf-tabular text-[15px] font-semibold ${amountClass}`}>
                      {amountText}
                    </p>
                    <p className="kf-tabular mt-0.5 text-[11.5px] text-[var(--kf-text-tertiary)]">
                      {formatTimeId(tx.occurredAt)}
                    </p>
                  </div>
                </button>
              );
            })}
          </div>
        </div>
      ))}
    </div>
  );
}
