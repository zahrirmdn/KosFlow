import { useCallback, useEffect, useMemo, useState } from 'react';
import { CalendarPlus, CheckCircle2, Pencil, Plus, ReceiptText } from 'lucide-react';
import { EmptyStateCard } from '../../components/ui/EmptyStateCard';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { SkeletonCard } from '../../components/ui/SkeletonCard';
import { ApiClientError, kosFlowApi } from '../../lib/api';
import { formatRupiah } from '../../lib/format';
import { downloadBillReminderIcs } from '../../lib/ics';
import type { RecurringBillDTO } from '../../lib/types';
import { useThemeStore } from '../../stores/themeStore';
import { BillFormSheet } from './BillFormSheet';
import { PayBillSheet } from './PayBillSheet';

interface BillsPanelProps {
  month: string;
  onShowFeedback: (kind: 'success' | 'error', title: string, message: string) => void;
}

function resolveBillDisplayStatus(
  bill: RecurringBillDTO,
  month: string
): { label: string; rank: number; badgeClass: string } {
  if (bill.monthStatus === 'paid') {
    return {
      label: 'Lunas',
      rank: 3,
      badgeClass: 'bg-[#0A84FF]/12 text-[var(--kf-accent-text)]',
    };
  }
  if (bill.monthStatus === 'overdue') {
    return {
      label: 'Terlambat',
      rank: 0,
      badgeClass: 'bg-[var(--kf-danger-bg)] text-[var(--kf-danger-text)]',
    };
  }

  const now = new Date();
  const currentYm = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
  const isDueSoon =
    month === currentYm &&
    bill.dueDay >= now.getDate() &&
    bill.dueDay - now.getDate() <= 3;

  if (isDueSoon) {
    return {
      label: 'Jatuh Tempo Segera',
      rank: 1,
      badgeClass: 'bg-[var(--kf-warning-bg)] text-[var(--kf-warning-text)]',
    };
  }

  return {
    label: 'Akan Datang',
    rank: 2,
    badgeClass: 'bg-[var(--kf-bg-inset)] text-[var(--kf-text-secondary)]',
  };
}

export function BillsPanel({ month, onShowFeedback }: BillsPanelProps) {
  const { isBalanceHidden } = useThemeStore();

  const [bills, setBills] = useState<RecurringBillDTO[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const [formOpen, setFormOpen] = useState(false);
  const [editingBill, setEditingBill] = useState<RecurringBillDTO | null>(null);
  const [payingBill, setPayingBill] = useState<RecurringBillDTO | null>(null);

  const loadBills = useCallback(async () => {
    setIsLoading(true);
    setErrorMessage(null);
    try {
      const res = await kosFlowApi.getBills(month);
      setBills(res.bills);
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal memuat daftar tagihan.'
      );
    } finally {
      setIsLoading(false);
    }
  }, [month]);

  useEffect(() => {
    void loadBills();
  }, [loadBills]);

  const sortedBills = useMemo(() => {
    return [...bills].sort((a, b) => {
      const rankA = resolveBillDisplayStatus(a, month).rank;
      const rankB = resolveBillDisplayStatus(b, month).rank;
      if (rankA !== rankB) return rankA - rankB;
      return a.dueDay - b.dueDay;
    });
  }, [bills, month]);

  const unpaidBills = useMemo(
    () => bills.filter((b) => b.monthStatus !== 'paid'),
    [bills]
  );

  const totalUnpaidIdr = useMemo(
    () => unpaidBills.reduce((sum, b) => sum + b.amountIdr, 0),
    [unpaidBills]
  );

  if (isLoading && bills.length === 0) {
    return (
      <div className="space-y-4">
        <SkeletonCard height={120} label="Memuat ringkasan tagihan" />
        <SkeletonCard height={140} label="Memuat daftar tagihan" />
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {errorMessage && <ErrorBanner message={errorMessage} onRetry={() => void loadBills()} />}

      {/* Summary Card */}
      <div className="kf-card flex items-center justify-between gap-3 rounded-[24px] p-5">
        <div className="min-w-0">
          <p className="text-[12.5px] font-medium text-[var(--kf-text-secondary)]">
            Total Tagihan Belum Dibayar
          </p>
          <p className="kf-tabular mt-1 text-[26px] font-bold leading-tight text-[var(--kf-text-primary)]">
            {formatRupiah(totalUnpaidIdr, { hidden: isBalanceHidden })}
          </p>
          <p className="mt-1 text-[12px] text-[var(--kf-text-secondary)]">
            {unpaidBills.length} tagihan belum lunas dari {bills.length} total
          </p>
        </div>

        <button
          type="button"
          onClick={() => {
            setEditingBill(null);
            setFormOpen(true);
          }}
          className="flex min-h-[44px] shrink-0 items-center gap-1.5 rounded-full bg-[#006BE6] px-4 text-[13px] font-semibold text-white shadow-[0_6px_14px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#005EC9] active:scale-95"
        >
          <Plus className="h-4 w-4" strokeWidth={2.4} aria-hidden="true" />
          <span>Tagihan</span>
        </button>
      </div>

      {/* Bills List */}
      {sortedBills.length === 0 ? (
        <EmptyStateCard
          icon={ReceiptText}
          title="Belum ada tagihan rutin"
          message="Tambahkan sewa kos, listrik, internet, atau cicilan bulanan beserta pengingat kalender H-1."
          actionLabel="Tambah Tagihan"
          onAction={() => {
            setEditingBill(null);
            setFormOpen(true);
          }}
        />
      ) : (
        <div className="space-y-3">
          {sortedBills.map((bill) => {
            const statusInfo = resolveBillDisplayStatus(bill, month);
            const isPaid = bill.monthStatus === 'paid';

            return (
              <div key={bill.id} className="kf-card overflow-hidden rounded-[22px]">
                <div className="p-4">
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-1.5">
                        <h3 className="truncate text-[15.5px] font-bold text-[var(--kf-text-primary)]">
                          {bill.title}
                        </h3>
                        <span className="rounded-full bg-[var(--kf-bg-inset)] px-2 py-0.5 text-[10.5px] font-semibold text-[var(--kf-text-secondary)]">
                          {bill.billType === 'debt' ? 'Cicilan' : 'Tagihan'}
                        </span>
                      </div>
                      <p className="mt-1 text-[12.5px] text-[var(--kf-text-secondary)]">
                        Jatuh tempo tgl {bill.dueDay} • {bill.categoryName}
                      </p>
                    </div>

                    <div className="shrink-0 text-right">
                      <p className="kf-tabular text-[15.5px] font-bold text-[var(--kf-text-primary)]">
                        {formatRupiah(bill.amountIdr, { hidden: isBalanceHidden })}
                      </p>
                      <span
                        className={`mt-1 inline-block rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${statusInfo.badgeClass}`}
                      >
                        {statusInfo.label}
                      </span>
                    </div>
                  </div>
                </div>

                <div className="flex items-center justify-between gap-2 border-t border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3.5 py-2.5">
                  <div className="flex items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() => {
                        downloadBillReminderIcs(bill, month);
                        onShowFeedback(
                          'success',
                          'Pengingat Kalender Diunduh',
                          `File .ics H-1 pukul 09:00 untuk ${bill.title} siap ditambahkan ke kalender Anda.`
                        );
                      }}
                      className="kf-card inline-flex min-h-[38px] items-center gap-1.5 rounded-xl px-3 text-[12px] font-semibold text-[var(--kf-text-primary)] transition-transform active:scale-95"
                    >
                      <CalendarPlus className="h-3.5 w-3.5" aria-hidden="true" />
                      <span>Ingatkan (.ics)</span>
                    </button>

                    <button
                      type="button"
                      aria-label={`Edit tagihan ${bill.title}`}
                      onClick={() => {
                        setEditingBill(bill);
                        setFormOpen(true);
                      }}
                      className="kf-card flex h-[38px] w-[38px] items-center justify-center rounded-xl text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]"
                    >
                      <Pencil className="h-3.5 w-3.5" aria-hidden="true" />
                    </button>
                  </div>

                  {isPaid ? (
                    <span className="inline-flex items-center gap-1 text-[12.5px] font-semibold text-[var(--kf-accent-text)]">
                      <CheckCircle2 className="h-4 w-4" aria-hidden="true" />
                      <span>Sudah Dibayar</span>
                    </span>
                  ) : (
                    <button
                      type="button"
                      onClick={() => setPayingBill(bill)}
                      className="min-h-[38px] rounded-xl bg-[#006BE6] px-3.5 text-[12.5px] font-semibold text-white transition-transform hover:bg-[#005EC9] active:scale-95"
                    >
                      Bayar Sekarang
                    </button>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}

      <BillFormSheet
        open={formOpen}
        editingBill={editingBill}
        onClose={() => {
          setFormOpen(false);
          setEditingBill(null);
        }}
        onSaved={(title, message) => {
          void loadBills();
          onShowFeedback('success', title, message);
        }}
      />

      <PayBillSheet
        open={Boolean(payingBill)}
        bill={payingBill}
        month={month}
        onClose={() => setPayingBill(null)}
        onPaid={(title, message) => {
          void loadBills();
          onShowFeedback('success', title, message);
        }}
      />
    </div>
  );
}
