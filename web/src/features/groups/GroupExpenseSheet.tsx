import {
  useEffect,
  useId,
  useMemo,
  useRef,
  useState,
  type ChangeEvent,
  type FormEvent,
} from 'react';
import { Camera, Check, ImagePlus, Plus, RefreshCw, Trash2 } from 'lucide-react';
import { BottomSheet } from '../../components/ui/BottomSheet';
import { ErrorBanner } from '../../components/ui/ErrorBanner';
import { ApiClientError, createIdempotencyKey, kosFlowApi } from '../../lib/api';
import { resolveCategoryIcon } from '../../lib/categories';
import {
  formatRupiah,
  formatThousandsInput,
  getTodayDateInputValue,
  isoFromDateInput,
  parseRupiahInput,
} from '../../lib/format';
import { compressReceiptImage } from '../../lib/imageCompress';
import { resolveWalletInstitution } from '../../lib/institutions';
import { computeEqualSplitsPreview, computeItemizedSplitsPreview } from '../../lib/splitMath';
import type {
  GroupDTO,
  MemberBalanceDTO,
  ParsedReceiptItem,
  TransactionDetailResponse,
} from '../../lib/types';
import { useAuthStore } from '../../stores/authStore';
import { useFinanceStore } from '../../stores/financeStore';
import { useThemeStore } from '../../stores/themeStore';
import { WalletBrandBadge } from '../wallets/WalletBrandBadge';

export interface GroupExpenseScanDraft {
  totalAmountIdr: number;
  transactionDate: string | null;
  suggestedCategoryName: string | null;
  items: ParsedReceiptItem[];
  previewUrl?: string | null;
}

interface EditableItemRow {
  localId: string;
  name: string;
  quantity: number;
  unitPriceIdr: number;
  subtotalText: string;
  assignedMemberId: string | null;
}

type SplitTabMode = 'equal' | 'itemized' | 'exact';

interface GroupExpenseSheetProps {
  open: boolean;
  group: GroupDTO | null;
  availableGroups?: GroupDTO[];
  members: MemberBalanceDTO[];
  editingDetail?: TransactionDetailResponse | null;
  initialScanDraft?: GroupExpenseScanDraft | null;
  onClose: () => void;
  onSaved: (title: string, message: string) => void;
}

function makeLocalId(): string {
  return `it-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
}

export function GroupExpenseSheet({
  open,
  group,
  availableGroups = [],
  members,
  editingDetail,
  initialScanDraft,
  onClose,
  onSaved,
}: GroupExpenseSheetProps) {
  const { user } = useAuthStore();
  const { wallets, categories, createTransaction, updateTransaction } = useFinanceStore();
  const { isBalanceHidden } = useThemeStore();

  const cameraInputRef = useRef<HTMLInputElement | null>(null);
  const galleryInputRef = useRef<HTMLInputElement | null>(null);

  const [selectedGroupId, setSelectedGroupId] = useState<string>('');
  const [loadedMembers, setLoadedMembers] = useState<MemberBalanceDTO[]>([]);
  const [isLoadingMembers, setIsLoadingMembers] = useState(false);

  const [mode, setMode] = useState<SplitTabMode>('equal');
  const [amountInput, setAmountInput] = useState('');
  const [walletId, setWalletId] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [dateInput, setDateInput] = useState(getTodayDateInputValue);
  const [note, setNote] = useState('');
  const [participantIds, setParticipantIds] = useState<string[]>([]);
  const [exactInputs, setExactInputs] = useState<Record<string, string>>({});
  const [items, setItems] = useState<EditableItemRow[]>([]);
  const [adjustmentInput, setAdjustmentInput] = useState('0');
  const [scanPreviewUrl, setScanPreviewUrl] = useState<string | null>(null);
  const [isScanning, setIsScanning] = useState(false);
  const [scanError, setScanError] = useState<string | null>(null);
  const [idempotencyKey, setIdempotencyKey] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const amountId = useId();
  const adjustmentId = useId();
  const dateId = useId();
  const noteId = useId();

  const isEditing = Boolean(editingDetail);
  const isGroupLocked = Boolean(group) || isEditing;

  const expenseCategories = useMemo(
    () => categories.filter((c) => c.type === 'expense'),
    [categories]
  );

  const activeMembers = useMemo(() => {
    const source = isGroupLocked && members.length > 0 ? members : loadedMembers;
    return source.filter((m) => m.isActive);
  }, [isGroupLocked, members, loadedMembers]);

  const myMemberId = useMemo(() => {
    if (editingDetail?.payer.memberId) return editingDetail.payer.memberId;
    if (!user?.id) return activeMembers[0]?.memberId ?? '';
    return activeMembers.find((m) => m.userId === user.id)?.memberId ?? activeMembers[0]?.memberId ?? '';
  }, [editingDetail, user?.id, activeMembers]);

  // Initialize form when opened
  useEffect(() => {
    if (!open) return;
    setErrorMessage(null);
    setScanError(null);
    setIdempotencyKey(createIdempotencyKey());

    const resolvedGroupId =
      editingDetail?.transaction.groupId ??
      group?.id ??
      availableGroups[0]?.id ??
      '';
    setSelectedGroupId(resolvedGroupId);

    const defaultWallet =
      (editingDetail?.transaction.walletId &&
        wallets.find((w) => w.id === editingDetail.transaction.walletId)) ||
      wallets.find((w) => w.isDefault) ||
      wallets[0];
    setWalletId(defaultWallet?.id ?? '');

    if (editingDetail) {
      const tx = editingDetail.transaction;
      setAmountInput(formatThousandsInput(String(tx.totalAmountIdr)));
      setDateInput(tx.occurredAt.slice(0, 10));
      setNote(tx.note ?? '');
      setCategoryId(tx.categoryId ?? expenseCategories[0]?.categoryId ?? '');
      setScanPreviewUrl(null);

      if (editingDetail.items.length > 0) {
        setMode('itemized');
        const mappedItems: EditableItemRow[] = editingDetail.items.map((it) => ({
          localId: it.id,
          name: it.name,
          quantity: it.quantity,
          unitPriceIdr: it.unitPriceIdr,
          subtotalText: formatThousandsInput(String(it.subtotalIdr)),
          assignedMemberId: it.assignedMemberId,
        }));
        setItems(mappedItems);
        const sub = editingDetail.items.reduce((s, it) => s + it.subtotalIdr, 0);
        setAdjustmentInput(formatThousandsInput(String(tx.totalAmountIdr - sub), true) || '0');
      } else {
        setMode('equal');
        setItems([]);
        setAdjustmentInput('0');
      }

      const splitMemberIds = editingDetail.splits.map((s) => s.debtorMemberId);
      setParticipantIds(splitMemberIds);
      const nextExact: Record<string, string> = {};
      for (const s of editingDetail.splits) {
        nextExact[s.debtorMemberId] = formatThousandsInput(String(s.owedAmountIdr));
      }
      setExactInputs(nextExact);
      return;
    }

    if (initialScanDraft) {
      setScanPreviewUrl(initialScanDraft.previewUrl ?? null);
      setAmountInput(
        initialScanDraft.totalAmountIdr > 0
          ? formatThousandsInput(String(initialScanDraft.totalAmountIdr))
          : ''
      );
      setDateInput(initialScanDraft.transactionDate || getTodayDateInputValue());
      // STRICT RULE: note MUST remain empty "" when populated from scan
      setNote('');

      const matchedCat = initialScanDraft.suggestedCategoryName
        ? expenseCategories.find(
            (c) =>
              c.categoryName.trim().toLowerCase() ===
              initialScanDraft.suggestedCategoryName!.trim().toLowerCase()
          )
        : undefined;
      setCategoryId(matchedCat?.categoryId ?? expenseCategories[0]?.categoryId ?? '');

      if (initialScanDraft.items.length > 0) {
        setMode('itemized');
        const rows: EditableItemRow[] = initialScanDraft.items.map((it) => ({
          localId: makeLocalId(),
          name: it.name,
          quantity: Math.max(1, it.quantity),
          unitPriceIdr: it.unitPriceIdr,
          subtotalText: formatThousandsInput(String(it.subtotalIdr)),
          assignedMemberId: null,
        }));
        setItems(rows);
        const sub = initialScanDraft.items.reduce((s, it) => s + it.subtotalIdr, 0);
        const diff = initialScanDraft.totalAmountIdr - sub;
        setAdjustmentInput(diff === 0 ? '0' : formatThousandsInput(String(diff), true));
      } else {
        setMode('equal');
        setItems([]);
        setAdjustmentInput('0');
      }
      setExactInputs({});
      return;
    }

    // Fresh create mode
    setMode('equal');
    setAmountInput('');
    setDateInput(getTodayDateInputValue());
    setNote('');
    setCategoryId(expenseCategories[0]?.categoryId ?? '');
    setItems([]);
    setAdjustmentInput('0');
    setExactInputs({});
    setScanPreviewUrl(null);
  }, [open, editingDetail, initialScanDraft, group, availableGroups, wallets, expenseCategories]);

  // Load members when group is selectable dynamically (or sync participants when members change)
  useEffect(() => {
    if (!open || !selectedGroupId) return;

    if (isGroupLocked && members.length > 0) {
      setLoadedMembers(members);
      if (!isEditing) {
        setParticipantIds(members.filter((m) => m.isActive).map((m) => m.memberId));
      }
      return;
    }

    let cancelled = false;
    setIsLoadingMembers(true);
    kosFlowApi
      .getGroupBalances(selectedGroupId)
      .then((res) => {
        if (!cancelled) {
          setLoadedMembers(res.memberBalances);
          const activeIds = res.memberBalances
            .filter((m) => m.isActive)
            .map((m) => m.memberId);
          setParticipantIds(activeIds);
        }
      })
      .catch(() => {
        if (!cancelled) setLoadedMembers([]);
      })
      .finally(() => {
        if (!cancelled) setIsLoadingMembers(false);
      });

    return () => {
      cancelled = true;
    };
  }, [open, selectedGroupId, isGroupLocked, isEditing, members]);

  const itemsSubtotalIdr = useMemo(
    () => items.reduce((sum, row) => sum + parseRupiahInput(row.subtotalText), 0),
    [items]
  );

  const adjustmentIdr = useMemo(
    () => parseRupiahInput(adjustmentInput, true),
    [adjustmentInput]
  );

  const totalAmountIdr = useMemo(() => {
    if (mode === 'itemized' && items.length > 0) {
      return Math.max(0, itemsSubtotalIdr + adjustmentIdr);
    }
    return parseRupiahInput(amountInput);
  }, [mode, items.length, itemsSubtotalIdr, adjustmentIdr, amountInput]);

  // Live deterministic split preview
  const splitPreview = useMemo(() => {
    if (totalAmountIdr <= 0) {
      return { shares: [], payerShareIdr: 0, receivableIdr: 0 };
    }

    if (mode === 'exact') {
      const shares = activeMembers
        .map((m) => ({
          memberId: m.memberId,
          grossIdr: parseRupiahInput(exactInputs[m.memberId] ?? ''),
          finalIdr: parseRupiahInput(exactInputs[m.memberId] ?? ''),
        }))
        .filter((s) => s.finalIdr > 0);
      const payerShareIdr = shares.find((s) => s.memberId === myMemberId)?.finalIdr ?? 0;
      return {
        shares,
        payerShareIdr,
        receivableIdr: Math.max(0, totalAmountIdr - payerShareIdr),
      };
    }

    if (mode === 'itemized' && items.length > 0) {
      return computeItemizedSplitsPreview({
        totalAmountIdr,
        payerMemberId: myMemberId,
        participantMemberIds: participantIds,
        items: items.map((it) => ({
          name: it.name,
          subtotalIdr: parseRupiahInput(it.subtotalText),
          assignedMemberId: it.assignedMemberId,
        })),
      });
    }

    return computeEqualSplitsPreview({
      totalAmountIdr,
      payerMemberId: myMemberId,
      participantMemberIds: participantIds,
    });
  }, [mode, totalAmountIdr, activeMembers, exactInputs, myMemberId, participantIds, items]);

  const exactAllocatedSumIdr = useMemo(
    () =>
      activeMembers.reduce(
        (sum, m) => sum + parseRupiahInput(exactInputs[m.memberId] ?? ''),
        0
      ),
    [activeMembers, exactInputs]
  );

  const exactDiffIdr = totalAmountIdr - exactAllocatedSumIdr;

  const handleToggleParticipant = (memberId: string) => {
    setParticipantIds((prev) =>
      prev.includes(memberId) ? prev.filter((id) => id !== memberId) : [...prev, memberId]
    );
  };

  const handleScanReceiptFile = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;

    setIsScanning(true);
    setScanError(null);
    setErrorMessage(null);

    try {
      const compressed = await compressReceiptImage(file);
      setScanPreviewUrl(compressed.previewDataUrl);

      const categoryNames = expenseCategories.map((c) => c.categoryName);
      const parsed = await kosFlowApi.parseReceipt({
        imageBase64: compressed.imageBase64,
        mimeType: compressed.mimeType,
        categories: categoryNames.length > 0 ? categoryNames : undefined,
      });

      if (parsed.totalAmountIdr > 0) {
        setAmountInput(formatThousandsInput(String(parsed.totalAmountIdr)));
      }
      if (parsed.transactionDate) {
        setDateInput(parsed.transactionDate);
      }
      if (parsed.suggestedCategoryName) {
        const match = expenseCategories.find(
          (c) =>
            c.categoryName.trim().toLowerCase() ===
            parsed.suggestedCategoryName!.trim().toLowerCase()
        );
        if (match) setCategoryId(match.categoryId);
      }

      // STRICT RULE: always keep note empty "" after OCR scan
      setNote('');

      if (parsed.items.length > 0) {
        setMode('itemized');
        const nextItems: EditableItemRow[] = parsed.items.map((it) => ({
          localId: makeLocalId(),
          name: it.name,
          quantity: Math.max(1, it.quantity),
          unitPriceIdr: it.unitPriceIdr,
          subtotalText: formatThousandsInput(String(it.subtotalIdr)),
          assignedMemberId: null,
        }));
        setItems(nextItems);
        const sub = parsed.items.reduce((s, it) => s + it.subtotalIdr, 0);
        const diff = parsed.totalAmountIdr - sub;
        setAdjustmentInput(diff === 0 ? '0' : formatThousandsInput(String(diff), true));
      } else {
        setMode('equal');
        setItems([]);
        setAdjustmentInput('0');
      }
    } catch (err) {
      setScanError(
        err instanceof ApiClientError || err instanceof Error
          ? `${err.message} Silakan isi nominal atau item secara manual.`
          : 'Gagal membaca struk. Silakan isi secara manual.'
      );
    } finally {
      setIsScanning(false);
    }
  };

  const handleAddManualItem = () => {
    setMode('itemized');
    setItems((prev) => [
      ...prev,
      {
        localId: makeLocalId(),
        name: '',
        quantity: 1,
        unitPriceIdr: 0,
        subtotalText: '',
        assignedMemberId: null,
      },
    ]);
  };

  const handleTotalPaidChangeInItemized = (raw: string) => {
    const formatted = formatThousandsInput(raw);
    setAmountInput(formatted);
    const nextTotal = parseRupiahInput(formatted);
    const nextAdj = nextTotal - itemsSubtotalIdr;
    setAdjustmentInput(nextAdj === 0 ? '0' : formatThousandsInput(String(nextAdj), true));
  };

  const handleSubmit = async (event: FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (!selectedGroupId) {
      setErrorMessage('Pilih grup kos tujuan terlebih dahulu.');
      return;
    }
    if (!walletId) {
      setErrorMessage('Pilih dompet pentalang terlebih dahulu.');
      return;
    }
    if (totalAmountIdr <= 0) {
      setErrorMessage('Total dibayar wajib lebih dari Rp0.');
      return;
    }

    if (mode === 'exact') {
      const allocations = activeMembers
        .map((m) => ({
          memberId: m.memberId,
          amountIdr: parseRupiahInput(exactInputs[m.memberId] ?? ''),
        }))
        .filter((a) => a.amountIdr > 0);

      if (allocations.length === 0) {
        setErrorMessage('Isi nominal pembagian untuk minimal satu anggota.');
        return;
      }
      if (exactDiffIdr !== 0) {
        setErrorMessage(
          `Jumlah pembagian custom harus tepat sama dengan total (${formatRupiah(totalAmountIdr)}).`
        );
        return;
      }

      setIsSubmitting(true);
      try {
        const trimmedNote = note.trim();
        if (editingDetail) {
          await updateTransaction(editingDetail.transaction.id, {
            walletId,
            categoryId: categoryId || null,
            totalAmountIdr,
            note: trimmedNote || null,
            occurredAt: isoFromDateInput(dateInput),
            splitMethod: 'exact',
            exactAllocations: allocations,
            items: null,
          });
          onClose();
          onSaved('Patungan Diperbarui', 'Perubahan pembagian patungan berhasil disimpan.');
        } else {
          await createTransaction(
            {
              type: 'group_split',
              groupId: selectedGroupId,
              walletId,
              categoryId: categoryId || undefined,
              totalAmountIdr,
              note: trimmedNote || undefined,
              occurredAt: isoFromDateInput(dateInput),
              source: 'app',
              splitMethod: 'exact',
              exactAllocations: allocations,
            },
            idempotencyKey
          );
          onClose();
          onSaved('Patungan Dicatat', `${formatRupiah(totalAmountIdr)} berhasil dibagi ke grup.`);
        }
      } catch (err) {
        setErrorMessage(
          err instanceof ApiClientError ? err.message : 'Gagal menyimpan patungan.'
        );
      } finally {
        setIsSubmitting(false);
      }
      return;
    }

    // Equal or Itemized mode
    if (participantIds.length === 0) {
      setErrorMessage('Pilih minimal satu peserta patungan.');
      return;
    }

    const preparedItems =
      mode === 'itemized'
        ? items
            .map((it) => {
              const subtotal = parseRupiahInput(it.subtotalText);
              const qty = Math.max(1, it.quantity);
              const unitPrice =
                it.unitPriceIdr > 0 ? it.unitPriceIdr : Math.floor(subtotal / qty);
              return {
                name: it.name.trim(),
                quantity: qty,
                unitPriceIdr: unitPrice,
                subtotalIdr: subtotal,
                assignedMemberId: it.assignedMemberId,
              };
            })
            .filter((it) => it.name.length > 0 && it.subtotalIdr > 0)
        : [];

    if (mode === 'itemized' && preparedItems.length === 0) {
      setErrorMessage('Tambahkan minimal satu item valid atau pindah ke mode Bagi Rata.');
      return;
    }

    // Ensure every member referenced in `Khusus: Nama` is included or valid
    const mergedParticipants = Array.from(
      new Set([
        ...participantIds,
        ...preparedItems
          .map((it) => it.assignedMemberId)
          .filter((id): id is string => Boolean(id)),
      ])
    );

    setIsSubmitting(true);
    try {
      const trimmedNote = note.trim();
      if (editingDetail) {
        await updateTransaction(editingDetail.transaction.id, {
          walletId,
          categoryId: categoryId || null,
          totalAmountIdr,
          note: trimmedNote || null,
          occurredAt: isoFromDateInput(dateInput),
          splitMethod: 'equal',
          participantMemberIds: mergedParticipants,
          items: preparedItems.length > 0 ? preparedItems : null,
        });
        onClose();
        onSaved('Patungan Diperbarui', 'Perubahan patungan grup berhasil disimpan.');
      } else {
        await createTransaction(
          {
            type: 'group_split',
            groupId: selectedGroupId,
            walletId,
            categoryId: categoryId || undefined,
            totalAmountIdr,
            note: trimmedNote || undefined,
            occurredAt: isoFromDateInput(dateInput),
            source: 'app',
            splitMethod: 'equal',
            participantMemberIds: mergedParticipants,
            items: preparedItems.length > 0 ? preparedItems : undefined,
          },
          idempotencyKey
        );
        onClose();
        onSaved('Patungan Dicatat', `${formatRupiah(totalAmountIdr)} berhasil dicatat ke grup.`);
      }
    } catch (err) {
      setErrorMessage(
        err instanceof ApiClientError ? err.message : 'Gagal menyimpan patungan.'
      );
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <BottomSheet
      open={open}
      onClose={onClose}
      title={isEditing ? 'Edit Patungan Kos' : 'Catat Patungan Kos'}
      subtitle={
        group
          ? `Grup ${group.name}`
          : 'Pilih grup tujuan dan atur pembagian patungan secara presisi.'
      }
      footer={
        <div className="space-y-2.5">
          <div className="flex items-center justify-between text-[12.5px] font-semibold">
            <span className="text-[var(--kf-text-secondary)]">
              Beban Pribadi:{' '}
              <strong className="kf-tabular text-[var(--kf-text-primary)]">
                {formatRupiah(splitPreview.payerShareIdr, { hidden: isBalanceHidden })}
              </strong>
            </span>
            <span className="text-[var(--kf-text-secondary)]">
              Piutang:{' '}
              <strong className="kf-tabular text-[var(--kf-success-text)]">
                {formatRupiah(splitPreview.receivableIdr, { hidden: isBalanceHidden })}
              </strong>
            </span>
          </div>

          <button
            type="submit"
            form="group-expense-form"
            disabled={isSubmitting || wallets.length === 0}
            className="flex h-[52px] w-full items-center justify-center rounded-2xl bg-[#0A84FF] text-[18px] font-semibold text-white shadow-[0_8px_18px_rgba(10,132,255,0.28)] transition-transform hover:bg-[#0077ED] active:scale-[0.98] disabled:opacity-60"
          >
            {isSubmitting
              ? 'Menyimpan...'
              : isEditing
                ? 'Simpan Perubahan'
                : 'Simpan Patungan'}
          </button>
        </div>
      }
    >
      <input
        ref={cameraInputRef}
        type="file"
        accept="image/*"
        capture="environment"
        onChange={(e) => void handleScanReceiptFile(e)}
        className="hidden"
      />
      <input
        ref={galleryInputRef}
        type="file"
        accept="image/*"
        onChange={(e) => void handleScanReceiptFile(e)}
        className="hidden"
      />

      <form id="group-expense-form" onSubmit={handleSubmit} className="space-y-4" noValidate>
        {/* Group Selector (when opened globally from ScanReceiptSheet) */}
        {!isGroupLocked && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Pilih Grup Kos
            </p>
            {availableGroups.length === 0 ? (
              <p className="rounded-xl bg-[var(--kf-bg-inset)] p-3 text-[13px] text-[var(--kf-text-secondary)]">
                Anda belum tergabung di grup kos mana pun. Buat atau gabung grup di tab Grup Kos terlebih dahulu.
              </p>
            ) : (
              <div className="flex gap-2 overflow-x-auto pb-1">
                {availableGroups.map((g) => {
                  const selected = g.id === selectedGroupId;
                  return (
                    <button
                      key={g.id}
                      type="button"
                      onClick={() => setSelectedGroupId(g.id)}
                      className={`min-h-[42px] shrink-0 rounded-2xl border px-3.5 text-[13px] font-semibold transition-colors ${
                        selected
                          ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                          : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                      }`}
                    >
                      {g.name}
                    </button>
                  );
                })}
              </div>
            )}
          </div>
        )}

        {/* Scan Struk AI Strip */}
        <div className="kf-card flex items-center justify-between gap-2.5 rounded-2xl p-3">
          <div className="flex min-w-0 items-center gap-2.5">
            {scanPreviewUrl && (
              <img
                src={scanPreviewUrl}
                alt="Pratinjau struk patungan"
                width={42}
                height={42}
                className="h-10 w-10 shrink-0 rounded-lg border border-[var(--kf-border-subtle)] object-cover"
              />
            )}
            <div className="min-w-0">
              <p className="text-[13px] font-semibold text-[var(--kf-text-primary)]">
                Scan Struk Belanja AI
              </p>
              <p className="truncate text-[11.5px] text-[var(--kf-text-secondary)]">
                {isScanning
                  ? 'Membaca harga item asli...'
                  : 'Ekstrak nominal & rincian barang otomatis'}
              </p>
            </div>
          </div>

          <div className="flex shrink-0 gap-1.5">
            <button
              type="button"
              disabled={isScanning}
              onClick={() => cameraInputRef.current?.click()}
              aria-label="Foto struk dengan kamera"
              className="kf-inset flex h-10 w-10 items-center justify-center rounded-xl text-[var(--kf-text-primary)]"
            >
              {isScanning ? (
                <RefreshCw className="h-4 w-4 animate-spin" aria-hidden="true" />
              ) : (
                <Camera className="h-4 w-4" aria-hidden="true" />
              )}
            </button>
            <button
              type="button"
              disabled={isScanning}
              onClick={() => galleryInputRef.current?.click()}
              aria-label="Pilih foto struk dari galeri"
              className="kf-inset flex h-10 w-10 items-center justify-center rounded-xl text-[var(--kf-text-primary)]"
            >
              <ImagePlus className="h-4 w-4" aria-hidden="true" />
            </button>
          </div>
        </div>

        {scanError && <ErrorBanner message={scanError} />}

        {/* Mode Switcher */}
        <div
          role="tablist"
          aria-label="Metode pembagian patungan"
          className="grid grid-cols-3 gap-1 rounded-full border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-pill-track)] p-1"
        >
          {(
            [
              { id: 'equal', label: 'Bagi Rata' },
              { id: 'itemized', label: 'Item Struk' },
              { id: 'exact', label: 'Custom' },
            ] as Array<{ id: SplitTabMode; label: string }>
          ).map((opt) => {
            const active = mode === opt.id;
            return (
              <button
                key={opt.id}
                type="button"
                role="tab"
                aria-selected={active}
                onClick={() => {
                  if (opt.id === 'itemized' && items.length === 0) {
                    setItems([
                      {
                        localId: makeLocalId(),
                        name: '',
                        quantity: 1,
                        unitPriceIdr: 0,
                        subtotalText: '',
                        assignedMemberId: null,
                      },
                    ]);
                  }
                  setMode(opt.id);
                  setErrorMessage(null);
                }}
                className={`h-9 rounded-full text-[12.5px] transition-all ${
                  active
                    ? 'kf-card font-semibold text-[var(--kf-text-primary)]'
                    : 'font-medium text-[var(--kf-text-secondary)] hover:text-[var(--kf-text-primary)]'
                }`}
              >
                {opt.label}
              </button>
            );
          })}
        </div>

        {/* Total Amount (Equal / Exact) */}
        {(mode !== 'itemized' || items.length === 0) && (
          <div className="kf-card rounded-[22px] p-4">
            <label
              htmlFor={amountId}
              className="block text-[12.5px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Total Dibayar Pentalang
            </label>
            <div className="mt-1.5 flex items-baseline gap-1.5">
              <span className="text-[22px] font-bold text-[var(--kf-text-secondary)]">Rp</span>
              <input
                id={amountId}
                type="text"
                inputMode="numeric"
                value={amountInput}
                onChange={(e) => setAmountInput(formatThousandsInput(e.target.value))}
                placeholder="0"
                className="kf-tabular w-full bg-transparent text-[30px] font-bold leading-tight text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:outline-none"
              />
            </div>
          </div>
        )}

        {/* Itemized Receipt List + Transparent Summary Block */}
        {mode === 'itemized' && (
          <div className="space-y-3">
            <div className="flex items-center justify-between">
              <h3 className="text-[14px] font-semibold text-[var(--kf-text-primary)]">
                Rincian Barang ({items.length})
              </h3>
              <button
                type="button"
                onClick={handleAddManualItem}
                className="inline-flex min-h-[36px] items-center gap-1 rounded-full bg-[#006BE6] px-3 text-[12px] font-semibold text-white"
              >
                <Plus className="h-3.5 w-3.5" aria-hidden="true" />
                <span>Item</span>
              </button>
            </div>

            <div className="space-y-2.5">
              {items.map((item, idx) => (
                <div key={item.localId} className="kf-card space-y-2.5 rounded-2xl p-3">
                  <div className="flex items-center gap-2">
                    <input
                      type="text"
                      aria-label={`Nama barang ${idx + 1}`}
                      value={item.name}
                      onChange={(e) =>
                        setItems((prev) =>
                          prev.map((row) =>
                            row.localId === item.localId ? { ...row, name: e.target.value } : row
                          )
                        )
                      }
                      placeholder="Nama menu atau barang"
                      className="h-10 min-w-0 flex-1 rounded-xl border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-3 text-[13.5px] font-medium text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none"
                    />

                    <div className="flex h-10 w-[124px] shrink-0 items-center gap-1 rounded-xl border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-2.5">
                      <span className="text-[12px] font-semibold text-[var(--kf-text-secondary)]">
                        Rp
                      </span>
                      <input
                        type="text"
                        inputMode="numeric"
                        aria-label={`Harga asli barang ${idx + 1}`}
                        value={item.subtotalText}
                        onChange={(e) => {
                          const formatted = formatThousandsInput(e.target.value);
                          const numeric = parseRupiahInput(formatted);
                          setItems((prev) =>
                            prev.map((row) =>
                              row.localId === item.localId
                                ? {
                                    ...row,
                                    subtotalText: formatted,
                                    unitPriceIdr: Math.floor(numeric / Math.max(1, row.quantity)),
                                  }
                                : row
                            )
                          );
                        }}
                        placeholder="0"
                        className="kf-tabular w-full bg-transparent text-right text-[13.5px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
                      />
                    </div>

                    <button
                      type="button"
                      aria-label={`Hapus item ${item.name || idx + 1}`}
                      onClick={() =>
                        setItems((prev) => prev.filter((row) => row.localId !== item.localId))
                      }
                      className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl text-[var(--kf-danger-text)] hover:bg-[var(--kf-danger-bg)]"
                    >
                      <Trash2 className="h-4 w-4" aria-hidden="true" />
                    </button>
                  </div>

                  {/* Patungan vs Khusus: Nama */}
                  <div className="flex flex-wrap items-center gap-1.5">
                    <button
                      type="button"
                      onClick={() =>
                        setItems((prev) =>
                          prev.map((row) =>
                            row.localId === item.localId
                              ? { ...row, assignedMemberId: null }
                              : row
                          )
                        )
                      }
                      className={`min-h-[32px] rounded-full px-2.5 text-[11.5px] font-semibold transition-colors ${
                        item.assignedMemberId === null
                          ? 'bg-[#006BE6] text-white'
                          : 'kf-inset text-[var(--kf-text-secondary)]'
                      }`}
                    >
                      Patungan
                    </button>

                    {activeMembers.map((member) => {
                      const isAssigned = item.assignedMemberId === member.memberId;
                      return (
                        <button
                          key={member.memberId}
                          type="button"
                          onClick={() =>
                            setItems((prev) =>
                              prev.map((row) =>
                                row.localId === item.localId
                                  ? { ...row, assignedMemberId: member.memberId }
                                  : row
                              )
                            )
                          }
                          className={`min-h-[32px] rounded-full px-2.5 text-[11.5px] font-semibold transition-colors ${
                            isAssigned
                              ? 'bg-[#1C1F26] text-white dark:bg-[#F5F5F7] dark:text-[#111113]'
                              : 'kf-inset text-[var(--kf-text-secondary)]'
                          }`}
                        >
                          Khusus: {member.displayName}
                        </button>
                      );
                    })}
                  </div>
                </div>
              ))}
            </div>

            {/* Separate Transparent Summary Block */}
            {items.length > 0 && (
              <div className="kf-card space-y-2.5 rounded-2xl p-4">
                <div className="flex items-center justify-between text-[13px]">
                  <span className="text-[var(--kf-text-secondary)]">Subtotal Barang</span>
                  <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                    {formatRupiah(itemsSubtotalIdr)}
                  </span>
                </div>

                <div className="flex items-center justify-between gap-3 text-[13px]">
                  <label
                    htmlFor={adjustmentId}
                    className="text-[var(--kf-text-secondary)]"
                  >
                    Diskon / Biaya Tambahan
                  </label>
                  <div className="flex h-9 w-[140px] items-center gap-1 rounded-xl border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-2.5">
                    <span className="text-[12px] font-semibold text-[var(--kf-text-secondary)]">
                      Rp
                    </span>
                    <input
                      id={adjustmentId}
                      type="text"
                      inputMode="text"
                      value={adjustmentInput}
                      onChange={(e) => {
                        const formatted = formatThousandsInput(e.target.value, true);
                        setAdjustmentInput(formatted || '0');
                      }}
                      className="kf-tabular w-full bg-transparent text-right text-[13px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
                    />
                  </div>
                </div>

                <div className="flex items-center justify-between gap-3 border-t border-[var(--kf-border-subtle)] pt-2.5 text-[14px] font-bold">
                  <label htmlFor={amountId} className="text-[var(--kf-text-primary)]">
                    Total Dibayar
                  </label>
                  <div className="flex h-10 w-[160px] items-center gap-1 rounded-xl border border-[#0A84FF]/40 bg-[var(--kf-bg-inset)] px-2.5">
                    <span className="text-[12.5px] font-semibold text-[var(--kf-text-secondary)]">
                      Rp
                    </span>
                    <input
                      id={amountId}
                      type="text"
                      inputMode="numeric"
                      value={formatThousandsInput(String(totalAmountIdr))}
                      onChange={(e) => handleTotalPaidChangeInItemized(e.target.value)}
                      className="kf-tabular w-full bg-transparent text-right text-[15px] font-bold text-[var(--kf-text-primary)] focus:outline-none"
                    />
                  </div>
                </div>
              </div>
            )}
          </div>
        )}

        {/* Participants Selector (Equal / Itemized) */}
        {mode !== 'exact' && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              {mode === 'itemized' ? 'Peserta Item Patungan' : 'Peserta Bagi Rata'}
            </p>
            {isLoadingMembers ? (
              <p className="text-[13px] text-[var(--kf-text-secondary)]">Memuat anggota grup...</p>
            ) : (
              <div className="flex flex-wrap gap-2">
                {activeMembers.map((member) => {
                  const selected = participantIds.includes(member.memberId);
                  return (
                    <button
                      key={member.memberId}
                      type="button"
                      onClick={() => handleToggleParticipant(member.memberId)}
                      className={`inline-flex min-h-[40px] items-center gap-1.5 rounded-full border px-3.5 text-[13px] font-semibold transition-colors ${
                        selected
                          ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                          : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-secondary)]'
                      }`}
                    >
                      {selected && (
                        <Check className="h-3.5 w-3.5 text-[var(--kf-accent-text)]" aria-hidden="true" />
                      )}
                      <span>{member.displayName}</span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>
        )}

        {/* Custom Exact Inputs */}
        {mode === 'exact' && (
          <div className="space-y-2.5">
            <div className="flex items-center justify-between text-[13px]">
              <span className="font-semibold text-[var(--kf-text-secondary)]">
                Nominal Per Anggota
              </span>
              <span
                className={`kf-tabular font-semibold ${
                  exactDiffIdr === 0
                    ? 'text-[var(--kf-success-text)]'
                    : 'text-[var(--kf-danger-text)]'
                }`}
              >
                {exactDiffIdr === 0
                  ? 'Pas Rp0'
                  : `Selisih ${formatRupiah(exactDiffIdr)}`}
              </span>
            </div>

            {activeMembers.map((member) => (
              <div
                key={member.memberId}
                className="kf-card flex items-center justify-between gap-3 rounded-2xl px-3.5 py-2.5"
              >
                <span className="min-w-0 truncate text-[14px] font-semibold text-[var(--kf-text-primary)]">
                  {member.displayName}
                </span>
                <div className="flex h-10 w-[144px] shrink-0 items-center gap-1 rounded-xl border border-[var(--kf-border-subtle)] bg-[var(--kf-bg-inset)] px-2.5">
                  <span className="text-[12px] font-semibold text-[var(--kf-text-secondary)]">
                    Rp
                  </span>
                  <input
                    type="text"
                    inputMode="numeric"
                    aria-label={`Nominal patungan untuk ${member.displayName}`}
                    value={exactInputs[member.memberId] ?? ''}
                    onChange={(e) =>
                      setExactInputs((prev) => ({
                        ...prev,
                        [member.memberId]: formatThousandsInput(e.target.value),
                      }))
                    }
                    placeholder="0"
                    className="kf-tabular w-full bg-transparent text-right text-[14px] font-semibold text-[var(--kf-text-primary)] focus:outline-none"
                  />
                </div>
              </div>
            ))}
          </div>
        )}

        {/* Live Per-Member Distribution Preview */}
        {splitPreview.shares.length > 0 && mode !== 'exact' && (
          <div className="kf-inset space-y-1.5 rounded-2xl p-3.5">
            <p className="text-[12px] font-semibold text-[var(--kf-text-secondary)]">
              Simulasi Pembagian Porsi
            </p>
            {splitPreview.shares.map((share) => {
              const memberName =
                activeMembers.find((m) => m.memberId === share.memberId)?.displayName ?? 'Anggota';
              return (
                <div
                  key={share.memberId}
                  className="flex items-center justify-between text-[13px]"
                >
                  <span className="text-[var(--kf-text-primary)]">{memberName}</span>
                  <span className="kf-tabular font-semibold text-[var(--kf-text-primary)]">
                    {formatRupiah(share.finalIdr, { hidden: isBalanceHidden })}
                  </span>
                </div>
              );
            })}
          </div>
        )}

        {/* Wallet Payer Selector */}
        <div>
          <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
            Dompet Pentalang
          </p>
          <div className="flex gap-2 overflow-x-auto pb-1">
            {wallets.map((w) => {
              const selected = walletId === w.id;
              const inst = resolveWalletInstitution(w);
              return (
                <button
                  key={w.id}
                  type="button"
                  onClick={() => setWalletId(w.id)}
                  className={`flex min-h-[50px] shrink-0 items-center gap-2.5 rounded-2xl border px-3 py-2 text-left transition-colors ${
                    selected
                      ? 'border-[#0A84FF] bg-[#0A84FF]/12 text-[var(--kf-text-primary)] ring-1 ring-[#0A84FF]'
                      : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                  }`}
                >
                  <WalletBrandBadge institution={inst} size="sm" />
                  <div>
                    <p className="text-[13px] font-semibold leading-tight">{w.name}</p>
                    <p className="kf-tabular text-[11px] font-medium text-[var(--kf-text-secondary)]">
                      {formatRupiah(w.balanceIdr, { hidden: isBalanceHidden })}
                    </p>
                  </div>
                </button>
              );
            })}
          </div>
        </div>

        {/* Category Picker */}
        {expenseCategories.length > 0 && (
          <div>
            <p className="mb-2 text-[13px] font-semibold text-[var(--kf-text-secondary)]">
              Kategori
            </p>
            <div className="grid grid-cols-2 gap-2">
              {expenseCategories.map((cat) => {
                const selected = categoryId === cat.categoryId;
                const Icon = resolveCategoryIcon(cat.icon, 'group_split');
                return (
                  <button
                    key={cat.categoryId}
                    type="button"
                    onClick={() => setCategoryId(cat.categoryId)}
                    className={`flex min-h-[42px] items-center gap-2 rounded-xl border px-3 py-2 text-left transition-colors ${
                      selected
                        ? 'border-[#0A84FF] bg-[#0A84FF]/10 text-[var(--kf-text-primary)]'
                        : 'border-[var(--kf-border-subtle)] bg-[var(--kf-bg-card)] text-[var(--kf-text-primary)]'
                    }`}
                  >
                    <Icon
                      className={`h-4 w-4 shrink-0 ${
                        selected ? 'text-[var(--kf-accent-text)]' : 'text-[var(--kf-text-secondary)]'
                      }`}
                      aria-hidden="true"
                    />
                    <span className="truncate text-[12.5px] font-semibold">
                      {cat.categoryName}
                    </span>
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {/* Date & Note (note stays empty on scan) */}
        <div className="grid grid-cols-1 gap-3">
          <div>
            <label
              htmlFor={dateId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Tanggal
            </label>
            <input
              id={dateId}
              type="date"
              value={dateInput}
              onChange={(e) => setDateInput(e.target.value)}
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>

          <div>
            <label
              htmlFor={noteId}
              className="mb-1.5 block text-[13px] font-semibold text-[var(--kf-text-secondary)]"
            >
              Keterangan / Catatan (Opsional)
            </label>
            <input
              id={noteId}
              type="text"
              maxLength={500}
              value={note}
              onChange={(e) => setNote(e.target.value)}
              placeholder="Contoh: Makan malam kos bareng"
              className="kf-card h-12 w-full rounded-[14px] px-3.5 text-[15px] text-[var(--kf-text-primary)] placeholder:text-[var(--kf-text-tertiary)] focus:border-[#0A84FF] focus:outline-none focus:ring-2 focus:ring-[#0A84FF]/25"
            />
          </div>
        </div>

        {errorMessage && <ErrorBanner message={errorMessage} />}
      </form>
    </BottomSheet>
  );
}
