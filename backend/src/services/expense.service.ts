import { and, asc, desc, eq, inArray, isNull, ne, or, sql } from 'drizzle-orm';
import { db, type Database, type DbTransaction } from '../db/index.js';
import {
  billPayments,
  categories,
  expenseSplits,
  financialGoals,
  goalContributions,
  groupMembers,
  groups,
  settlements,
  transactionItems,
  transactions,
  users,
  wallets,
} from '../db/schema.js';
import { parsePaymentAccountInfo, type ParsedPaymentAccount } from '../lib/payment-account.js';
import { AppError } from './errors.js';

type QueryExecutor = Database | DbTransaction;

// ============================================================================
// Split Computation (Pure, Integer-Safe)
// ============================================================================

export type ComputeSplitsInput =
  | {
      splitMethod: 'equal';
      totalAmountIdr: number;
      payerMemberId: string;
      participantMemberIds: string[];
    }
  | {
      splitMethod: 'exact';
      totalAmountIdr: number;
      payerMemberId: string;
      exactAllocations: Array<{ memberId: string; amountIdr: number }>;
    };

export interface ComputedSplitItem {
  memberId: string;
  amountIdr: number;
}

export interface ComputeSplitsResult {
  splits: ComputedSplitItem[];
  personalShareIdr: number;
}

function assertPositiveSafeInt(value: number, fieldName: string): void {
  if (!Number.isSafeInteger(value) || value <= 0) {
    throw new AppError(
      400,
      'InvalidAmount',
      `${fieldName} harus berupa bilangan bulat positif (IDR).`
    );
  }
}

/**
 * Computes deterministic integer IDR splits.
 * - `equal`: divides `totalAmountIdr` evenly across participants and assigns any
 *   remainder (Rp1..RpN-1) deterministically to the payer (`payerMemberId`),
 *   or to the first participant if the payer is not a participant.
 * - `exact`: validates each allocation is a positive integer and the sum equals
 *   `totalAmountIdr` exactly.
 */
export function computeSplits(input: ComputeSplitsInput): ComputeSplitsResult {
  assertPositiveSafeInt(input.totalAmountIdr, 'totalAmountIdr');

  if (input.splitMethod === 'equal') {
    const uniqueParticipants = new Set(input.participantMemberIds);
    if (uniqueParticipants.size === 0) {
      throw new AppError(
        400,
        'EmptyParticipants',
        'Minimal harus ada 1 peserta pada patungan.'
      );
    }
    if (uniqueParticipants.size !== input.participantMemberIds.length) {
      throw new AppError(
        400,
        'DuplicateParticipants',
        'Daftar peserta patungan tidak boleh mengandung duplikat.'
      );
    }

    const count = input.participantMemberIds.length;
    const baseShare = Math.floor(input.totalAmountIdr / count);
    const remainder = input.totalAmountIdr - baseShare * count;

    if (baseShare <= 0) {
      throw new AppError(
        400,
        'SplitAmountTooSmall',
        'Nominal terlalu kecil untuk dibagi rata ke seluruh peserta.'
      );
    }

    const payerInParticipants = uniqueParticipants.has(input.payerMemberId);
    const remainderReceiverId = payerInParticipants
      ? input.payerMemberId
      : input.participantMemberIds[0]!;

    const splits: ComputedSplitItem[] = input.participantMemberIds.map((memberId) => ({
      memberId,
      amountIdr: memberId === remainderReceiverId ? baseShare + remainder : baseShare,
    }));

    const payerSplit = splits.find((s) => s.memberId === input.payerMemberId);
    return {
      splits,
      personalShareIdr: payerSplit ? payerSplit.amountIdr : 0,
    };
  }

  // Exact amount mode
  if (input.exactAllocations.length === 0) {
    throw new AppError(
      400,
      'EmptyAllocations',
      'Minimal harus ada 1 alokasi nominal pada exact split.'
    );
  }

  const seen = new Set<string>();
  let sum = 0;

  const splits: ComputedSplitItem[] = input.exactAllocations.map((item) => {
    if (seen.has(item.memberId)) {
      throw new AppError(
        400,
        'DuplicateParticipants',
        'Anggota pada exact split tidak boleh duplikat.'
      );
    }
    seen.add(item.memberId);
    assertPositiveSafeInt(item.amountIdr, `amountIdr (${item.memberId})`);
    sum += item.amountIdr;
    return { memberId: item.memberId, amountIdr: item.amountIdr };
  });

  if (sum !== input.totalAmountIdr) {
    throw new AppError(
      400,
      'SplitSumMismatch',
      `Total pembagian (${sum}) harus tepat sama dengan total transaksi (${input.totalAmountIdr}).`
    );
  }

  const payerSplit = splits.find((s) => s.memberId === input.payerMemberId);
  return {
    splits,
    personalShareIdr: payerSplit ? payerSplit.amountIdr : 0,
  };
}

export interface SplitItemInput {
  name: string;
  quantity: number;
  unitPriceIdr: number;
  subtotalIdr: number;
  assignedMemberId?: string | null;
}

/**
 * Computes deterministic itemized splits (v2.1):
 * 1. `assignedItems`: items with `assignedMemberId != null` are charged 100% (`subtotalIdr`)
 *    directly to that member (excluded from shared pool).
/**
 * Deterministic itemized + proportional integer split algorithm:
 * 1. If there are no items with `assignedMemberId`, split `totalAmountIdr` equally across
 *    `participantMemberIds` with deterministic remainder assigned to the payer.
 * 2. Otherwise compute each participant's gross share from original receipt item prices:
 *    - `assignedMemberId != null` goes 100% to that participant's gross share.
 *    - `assignedMemberId == null` (Patungan) is divided equally across `participantMemberIds`.
 * 3. Compute `grossTotal = sum(grossShare)`. If `grossTotal > 0 && grossTotal !== totalAmountIdr`,
 *    scale each share proportionally via integer arithmetic (`(gross * totalAmountIdr) / grossTotal`)
 *    and add any rounding remainder (`totalAmountIdr - sum(finalShare)`) to the payer.
 * 4. Invariant: sum of all member shares equals `totalAmountIdr` while `transaction_items` retain
 *    their original receipt prices unchanged.
 */
export function computeItemizedSplits(input: {
  totalAmountIdr: number;
  payerMemberId: string;
  participantMemberIds: string[];
  items: SplitItemInput[];
}): ComputeSplitsResult {
  assertPositiveSafeInt(input.totalAmountIdr, 'totalAmountIdr');

  const uniqueParticipants = new Set(input.participantMemberIds);
  if (uniqueParticipants.size === 0) {
    throw new AppError(400, 'EmptyParticipants', 'Minimal harus ada 1 peserta pada patungan.');
  }
  if (uniqueParticipants.size !== input.participantMemberIds.length) {
    throw new AppError(
      400,
      'DuplicateParticipants',
      'Daftar peserta patungan tidak boleh mengandung duplikat.'
    );
  }

  for (const item of input.items) {
    assertPositiveSafeInt(item.subtotalIdr, `subtotalIdr (${item.name})`);
  }

  const hasAssignedItem = input.items.some((item) => Boolean(item.assignedMemberId));
  if (input.items.length === 0 || !hasAssignedItem) {
    return computeSplits({
      splitMethod: 'equal',
      totalAmountIdr: input.totalAmountIdr,
      payerMemberId: input.payerMemberId,
      participantMemberIds: input.participantMemberIds,
    });
  }

  const remainderReceiverId = uniqueParticipants.has(input.payerMemberId)
    ? input.payerMemberId
    : input.participantMemberIds[0]!;

  const grossMap = new Map<string, number>();
  for (const memberId of input.participantMemberIds) {
    grossMap.set(memberId, 0);
  }

  let sharedGrossPoolIdr = 0;
  for (const item of input.items) {
    if (item.assignedMemberId) {
      grossMap.set(
        item.assignedMemberId,
        (grossMap.get(item.assignedMemberId) ?? 0) + item.subtotalIdr
      );
    } else {
      sharedGrossPoolIdr += item.subtotalIdr;
    }
  }

  if (sharedGrossPoolIdr > 0) {
    const count = input.participantMemberIds.length;
    const baseShare = Math.floor(sharedGrossPoolIdr / count);
    const remainder = sharedGrossPoolIdr - baseShare * count;
    for (const memberId of input.participantMemberIds) {
      const equalAmount = memberId === remainderReceiverId ? baseShare + remainder : baseShare;
      grossMap.set(memberId, (grossMap.get(memberId) ?? 0) + equalAmount);
    }
  }

  let grossTotal = 0;
  for (const val of grossMap.values()) {
    grossTotal += val;
  }

  if (grossTotal <= 0) {
    return computeSplits({
      splitMethod: 'equal',
      totalAmountIdr: input.totalAmountIdr,
      payerMemberId: input.payerMemberId,
      participantMemberIds: input.participantMemberIds,
    });
  }

  const finalMap = new Map<string, number>();
  if (grossTotal === input.totalAmountIdr) {
    for (const [memberId, grossShare] of grossMap.entries()) {
      finalMap.set(memberId, grossShare);
    }
  } else {
    const totalBig = BigInt(input.totalAmountIdr);
    const grossTotalBig = BigInt(grossTotal);
    let allocatedSum = 0;

    for (const [memberId, grossShare] of grossMap.entries()) {
      const scaled =
        grossShare > 0 ? Number((BigInt(grossShare) * totalBig) / grossTotalBig) : 0;
      finalMap.set(memberId, scaled);
      allocatedSum += scaled;
    }

    const roundingRemainder = input.totalAmountIdr - allocatedSum;
    if (roundingRemainder !== 0) {
      const receiverId = finalMap.has(input.payerMemberId)
        ? input.payerMemberId
        : remainderReceiverId;
      finalMap.set(receiverId, (finalMap.get(receiverId) ?? 0) + roundingRemainder);
    }
  }

  const splits: ComputedSplitItem[] = [];
  for (const [memberId, amountIdr] of finalMap.entries()) {
    if (amountIdr > 0) {
      splits.push({ memberId, amountIdr });
    }
  }

  const payerTotal = finalMap.get(input.payerMemberId) ?? 0;
  return {
    splits,
    personalShareIdr: payerTotal,
  };
}

// ============================================================================
// Atomic Group Split Expense Creation
// ============================================================================

export type CreateGroupSplitInput = {
  userId: string;
  groupId: string;
  walletId: string;
  categoryId?: string | null;
  totalAmountIdr: number;
  note?: string | null;
  receiptUrl?: string | null;
  source: 'app' | 'shortcut';
  idempotencyKey?: string | null;
  occurredAt?: Date;
  items?: SplitItemInput[];
} & (
  | {
      splitMethod: 'equal';
      participantMemberIds: string[];
    }
  | {
      splitMethod: 'exact';
      exactAllocations: Array<{ memberId: string; amountIdr: number }>;
    }
);

export async function createGroupSplitExpense(input: CreateGroupSplitInput) {
  assertPositiveSafeInt(input.totalAmountIdr, 'totalAmountIdr');

  return db.transaction(async (tx) => {
    // 1. Idempotency check (prevents duplicate charges on retry / Shortcut)
    if (input.idempotencyKey) {
      const [existingTx] = await tx
        .select()
        .from(transactions)
        .where(
          and(
            eq(transactions.userId, input.userId),
            eq(transactions.idempotencyKey, input.idempotencyKey),
            isNull(transactions.deletedAt)
          )
        )
        .limit(1);

      if (existingTx) {
        const existingSplits = await tx
          .select()
          .from(expenseSplits)
          .where(eq(expenseSplits.transactionId, existingTx.id));

        const [currentWallet] = await tx
          .select({ balanceIdr: wallets.balanceIdr })
          .from(wallets)
          .where(eq(wallets.id, existingTx.walletId))
          .limit(1);

        return {
          transaction: existingTx,
          splits: existingSplits,
          walletBalanceIdr: currentWallet?.balanceIdr ?? 0,
          idempotentReplay: true,
        };
      }
    }

    // 2. Validate wallet ownership & lock wallet row
    const [wallet] = await tx
      .select()
      .from(wallets)
      .where(
        and(
          eq(wallets.id, input.walletId),
          eq(wallets.userId, input.userId),
          eq(wallets.isArchived, false)
        )
      )
      .for('update')
      .limit(1);

    if (!wallet) {
      throw new AppError(404, 'WalletNotFound', 'Dompet tidak ditemukan atau bukan milik Anda.');
    }

    // 3. Validate category if provided
    if (input.categoryId) {
      const [cat] = await tx
        .select({ id: categories.id, userId: categories.userId })
        .from(categories)
        .where(eq(categories.id, input.categoryId))
        .limit(1);

      if (!cat || (cat.userId !== null && cat.userId !== input.userId)) {
        throw new AppError(404, 'CategoryNotFound', 'Kategori tidak ditemukan.');
      }
    }

    // 4. Validate group & active membership of payer
    const [group] = await tx
      .select()
      .from(groups)
      .where(and(eq(groups.id, input.groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
      .limit(1);

    if (!group) {
      throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan atau sudah diarsipkan.');
    }

    const [payerMember] = await tx
      .select()
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, input.groupId),
          eq(groupMembers.userId, input.userId),
          eq(groupMembers.isActive, true)
        )
      )
      .limit(1);

    if (!payerMember) {
      throw new AppError(
        403,
        'NotGroupMember',
        'Anda bukan anggota aktif dari grup ini.'
      );
    }

    // 5. Validate all target participant members + item assignees are active members of the group
    const targetMemberIds =
      input.splitMethod === 'equal'
        ? input.participantMemberIds
        : input.exactAllocations.map((a) => a.memberId);

    const assignedMemberIds = (input.items ?? [])
      .map((item) => item.assignedMemberId)
      .filter((id): id is string => typeof id === 'string' && id.length > 0);

    const uniqueTargetIds = Array.from(new Set([...targetMemberIds, ...assignedMemberIds]));
    if (uniqueTargetIds.length === 0) {
      throw new AppError(400, 'EmptyParticipants', 'Minimal harus ada 1 peserta patungan.');
    }

    const validMembers = await tx
      .select({ id: groupMembers.id })
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, input.groupId),
          eq(groupMembers.isActive, true),
          inArray(groupMembers.id, uniqueTargetIds)
        )
      );

    if (validMembers.length !== uniqueTargetIds.length) {
      throw new AppError(
        400,
        'InvalidGroupParticipants',
        'Sebagian peserta atau penerima item bukan anggota aktif dari grup ini.'
      );
    }

    // 6. Compute deterministic splits (with itemized assigned support on equal mode)
    const computed =
      input.splitMethod === 'equal'
        ? input.items && input.items.length > 0
          ? computeItemizedSplits({
              totalAmountIdr: input.totalAmountIdr,
              payerMemberId: payerMember.id,
              participantMemberIds: input.participantMemberIds,
              items: input.items,
            })
          : computeSplits({
              splitMethod: 'equal',
              totalAmountIdr: input.totalAmountIdr,
              payerMemberId: payerMember.id,
              participantMemberIds: input.participantMemberIds,
            })
        : computeSplits({
            splitMethod: 'exact',
            totalAmountIdr: input.totalAmountIdr,
            payerMemberId: payerMember.id,
            exactAllocations: input.exactAllocations,
          });

    // 7. Deduct payer's wallet balance by full totalAmountIdr
    const [updatedWallet] = await tx
      .update(wallets)
      .set({
        balanceIdr: sql`${wallets.balanceIdr} - ${input.totalAmountIdr}`,
        updatedAt: new Date(),
      })
      .where(eq(wallets.id, wallet.id))
      .returning({ balanceIdr: wallets.balanceIdr });

    // 8. Insert transaction with separate personalShareIdr & optional receiptUrl
    const [createdTx] = await tx
      .insert(transactions)
      .values({
        userId: input.userId,
        walletId: wallet.id,
        categoryId: input.categoryId ?? null,
        groupId: input.groupId,
        type: 'group_split',
        totalAmountIdr: input.totalAmountIdr,
        personalShareIdr: computed.personalShareIdr,
        note: input.note ?? null,
        receiptUrl: input.receiptUrl ?? null,
        source: input.source,
        idempotencyKey: input.idempotencyKey ?? null,
        occurredAt: input.occurredAt ?? new Date(),
      })
      .returning();

    // 8b. Insert itemized breakdown if provided
    if (input.items && input.items.length > 0) {
      await tx.insert(transactionItems).values(
        input.items.map((item, idx) => ({
          transactionId: createdTx!.id,
          name: item.name,
          quantity: item.quantity,
          unitPriceIdr: item.unitPriceIdr,
          subtotalIdr: item.subtotalIdr,
          assignedMemberId: item.assignedMemberId ?? null,
          sortOrder: idx,
        }))
      );
    }

    // 9. Insert expense_splits rows (positive owed amounts only)
    const splitValues = computed.splits
      .filter((item) => item.amountIdr > 0)
      .map((item) => {
        const isPayerOwnShare = item.memberId === payerMember.id;
        return {
          transactionId: createdTx!.id,
          groupId: input.groupId,
          creditorMemberId: payerMember.id,
          debtorMemberId: item.memberId,
          owedAmountIdr: item.amountIdr,
          paidAmountIdr: isPayerOwnShare ? item.amountIdr : 0,
          status: isPayerOwnShare ? ('settled' as const) : ('unpaid' as const),
        };
      });

    const createdSplits =
      splitValues.length > 0
        ? await tx.insert(expenseSplits).values(splitValues).returning()
        : [];

    return {
      transaction: createdTx!,
      splits: createdSplits,
      walletBalanceIdr: updatedWallet!.balanceIdr,
      idempotentReplay: false,
    };
  });
}

// ============================================================================
// Atomic Settlement Confirmation (with FIFO Allocation)
// ============================================================================

export interface ConfirmSettlementInput {
  settlementId: string;
  actorUserId: string;
  toWalletId?: string | null;
}

export async function confirmSettlement(input: ConfirmSettlementInput) {
  return db.transaction(async (tx) => {
    // 1. Lock settlement row
    const [settlement] = await tx
      .select()
      .from(settlements)
      .where(eq(settlements.id, input.settlementId))
      .for('update')
      .limit(1);

    if (!settlement) {
      throw new AppError(404, 'SettlementNotFound', 'Data pelunasan tidak ditemukan.');
    }

    // 2. Verify caller is the legitimate creditor (`toMember.userId === actorUserId`)
    const [creditorMember] = await tx
      .select()
      .from(groupMembers)
      .where(eq(groupMembers.id, settlement.toMemberId))
      .limit(1);

    if (!creditorMember || creditorMember.userId !== input.actorUserId) {
      throw new AppError(
        403,
        'NotSettlementCreditor',
        'Hanya kreditur penerima yang berhak mengonfirmasi pelunasan ini.'
      );
    }

    const [debtorMember] = await tx
      .select()
      .from(groupMembers)
      .where(eq(groupMembers.id, settlement.fromMemberId))
      .limit(1);

    // 3. Determine creditor's destination wallet if specified
    const resolvedToWalletId =
      input.toWalletId !== undefined ? input.toWalletId : settlement.toWalletId;

    if (resolvedToWalletId) {
      const [toWallet] = await tx
        .select()
        .from(wallets)
        .where(
          and(
            eq(wallets.id, resolvedToWalletId),
            eq(wallets.userId, input.actorUserId),
            eq(wallets.isArchived, false)
          )
        )
        .for('update')
        .limit(1);

      if (!toWallet) {
        throw new AppError(
          404,
          'CreditorWalletNotFound',
          'Dompet penerima tidak ditemukan atau bukan milik Anda.'
        );
      }
    }

    // 4. Guarded status transition: pending -> confirmed
    const now = new Date();
    const [confirmed] = await tx
      .update(settlements)
      .set({
        status: 'confirmed',
        toWalletId: resolvedToWalletId ?? null,
        confirmedByUserId: input.actorUserId,
        confirmedAt: now,
        updatedAt: now,
      })
      .where(and(eq(settlements.id, settlement.id), eq(settlements.status, 'pending')))
      .returning();

    if (!confirmed) {
      throw new AppError(
        409,
        'SettlementAlreadyProcessed',
        'Pelunasan ini sudah diproses sebelumnya.'
      );
    }

    // 5. Adjust wallet balances WITHOUT creating cashflow transactions
    if (resolvedToWalletId) {
      await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} + ${settlement.amountIdr}`,
          updatedAt: now,
        })
        .where(eq(wallets.id, resolvedToWalletId));
    }

    if (settlement.fromWalletId) {
      const [fromWallet] = await tx
        .select()
        .from(wallets)
        .where(
          and(
            eq(wallets.id, settlement.fromWalletId),
            eq(wallets.isArchived, false)
          )
        )
        .for('update')
        .limit(1);

      if (
        fromWallet &&
        (!debtorMember?.userId || fromWallet.userId === debtorMember.userId)
      ) {
        await tx
          .update(wallets)
          .set({
            balanceIdr: sql`${wallets.balanceIdr} - ${settlement.amountIdr}`,
            updatedAt: now,
          })
          .where(eq(wallets.id, fromWallet.id));
      }
    }

    // 6. FIFO allocation onto unpaid/partial expense_splits (creditor -> debtor)
    const openSplits = await tx
      .select()
      .from(expenseSplits)
      .where(
        and(
          eq(expenseSplits.groupId, settlement.groupId),
          eq(expenseSplits.creditorMemberId, settlement.toMemberId),
          eq(expenseSplits.debtorMemberId, settlement.fromMemberId),
          inArray(expenseSplits.status, ['unpaid', 'partial'])
        )
      )
      .orderBy(asc(expenseSplits.createdAt), asc(expenseSplits.id))
      .for('update');

    let remainingToAllocate = settlement.amountIdr;
    const allocatedSplits: Array<{
      splitId: string;
      allocatedAmountIdr: number;
      newStatus: 'partial' | 'settled';
    }> = [];

    for (const split of openSplits) {
      if (remainingToAllocate <= 0) break;

      const unpaidAmount = split.owedAmountIdr - split.paidAmountIdr;
      if (unpaidAmount <= 0) continue;

      const alloc = Math.min(remainingToAllocate, unpaidAmount);
      const newPaidAmount = split.paidAmountIdr + alloc;
      const newStatus: 'partial' | 'settled' =
        newPaidAmount >= split.owedAmountIdr ? 'settled' : 'partial';

      await tx
        .update(expenseSplits)
        .set({
          paidAmountIdr: newPaidAmount,
          status: newStatus,
          updatedAt: now,
        })
        .where(eq(expenseSplits.id, split.id));

      allocatedSplits.push({
        splitId: split.id,
        allocatedAmountIdr: alloc,
        newStatus,
      });
      remainingToAllocate -= alloc;
    }

    return {
      settlement: confirmed,
      allocatedSplits,
      unallocatedAmountIdr: remainingToAllocate,
    };
  });
}

// ============================================================================
// Atomic Settlement Rejection (REQ-SET-02)
// ============================================================================

export interface RejectSettlementInput {
  settlementId: string;
  actorUserId: string;
  reason: string;
}

export async function rejectSettlement(input: RejectSettlementInput) {
  const trimmedReason = input.reason.trim();
  if (trimmedReason.length < 3) {
    throw new AppError(
      400,
      'InvalidRejectionReason',
      'Alasan penolakan minimal 3 karakter.'
    );
  }

  return db.transaction(async (tx) => {
    const [settlement] = await tx
      .select()
      .from(settlements)
      .where(eq(settlements.id, input.settlementId))
      .for('update')
      .limit(1);

    if (!settlement) {
      throw new AppError(404, 'SettlementNotFound', 'Data pelunasan tidak ditemukan.');
    }

    const [creditorMember] = await tx
      .select()
      .from(groupMembers)
      .where(eq(groupMembers.id, settlement.toMemberId))
      .limit(1);

    if (!creditorMember || creditorMember.userId !== input.actorUserId) {
      throw new AppError(
        403,
        'NotSettlementCreditor',
        'Hanya kreditur penerima yang berhak menolak pelunasan ini.'
      );
    }

    const now = new Date();
    const [rejected] = await tx
      .update(settlements)
      .set({
        status: 'rejected',
        rejectionReason: trimmedReason,
        updatedAt: now,
      })
      .where(and(eq(settlements.id, settlement.id), eq(settlements.status, 'pending')))
      .returning();

    if (!rejected) {
      throw new AppError(
        409,
        'SettlementAlreadyProcessed',
        'Pelunasan ini sudah diproses sebelumnya.'
      );
    }

    return rejected;
  });
}

// ============================================================================
// Debt Simplification & Group Balances
// ============================================================================

export interface MemberBalanceSummary {
  memberId: string;
  userId: string | null;
  displayName: string;
  isGuest: boolean;
  isActive: boolean;
  avatarUrl?: string | null;
  paymentAccountInfo?: string | null;
  netBalanceIdr: number;
}

export interface SimplifiedDebtTransfer {
  fromMemberId: string;
  fromDisplayName: string;
  toMemberId: string;
  toDisplayName: string;
  amountIdr: number;
}

export interface GroupDebtsResult {
  groupId: string;
  memberBalances: MemberBalanceSummary[];
  simplifiedDebts: SimplifiedDebtTransfer[];
}

export interface DebtMemberInput {
  id: string;
  userId: string | null;
  displayName: string;
  isGuest: boolean;
  isActive: boolean;
}

export interface DebtSplitInput {
  creditorMemberId: string;
  debtorMemberId: string;
  owedAmountIdr: number;
}

export interface DebtSettlementInput {
  fromMemberId: string;
  toMemberId: string;
  amountIdr: number;
}

/**
 * Pure deterministic net-balance & greedy debt-simplification solver.
 * Guarantees zero-sum balances and minimal transfer edges across members.
 */
export function calculateGroupBalancesAndDebts(
  groupId: string,
  members: DebtMemberInput[],
  splits: DebtSplitInput[],
  confirmedSettlements: DebtSettlementInput[]
): GroupDebtsResult {
  const netMap = new Map<string, number>();

  for (const m of members) {
    netMap.set(m.id, 0);
  }

  for (const s of splits) {
    if (s.creditorMemberId === s.debtorMemberId) continue;
    netMap.set(s.creditorMemberId, (netMap.get(s.creditorMemberId) ?? 0) + s.owedAmountIdr);
    netMap.set(s.debtorMemberId, (netMap.get(s.debtorMemberId) ?? 0) - s.owedAmountIdr);
  }

  for (const st of confirmedSettlements) {
    netMap.set(st.fromMemberId, (netMap.get(st.fromMemberId) ?? 0) + st.amountIdr);
    netMap.set(st.toMemberId, (netMap.get(st.toMemberId) ?? 0) - st.amountIdr);
  }

  const memberBalances: MemberBalanceSummary[] = members.map((m) => ({
    memberId: m.id,
    userId: m.userId,
    displayName: m.displayName,
    isGuest: m.isGuest,
    isActive: m.isActive,
    netBalanceIdr: netMap.get(m.id) ?? 0,
  }));

  const creditors = memberBalances
    .filter((m) => m.netBalanceIdr > 0)
    .map((m) => ({
      memberId: m.memberId,
      displayName: m.displayName,
      remaining: m.netBalanceIdr,
    }))
    .sort((a, b) => b.remaining - a.remaining || a.memberId.localeCompare(b.memberId));

  const debtors = memberBalances
    .filter((m) => m.netBalanceIdr < 0)
    .map((m) => ({
      memberId: m.memberId,
      displayName: m.displayName,
      remaining: -m.netBalanceIdr,
    }))
    .sort((a, b) => b.remaining - a.remaining || a.memberId.localeCompare(b.memberId));

  const simplifiedDebts: SimplifiedDebtTransfer[] = [];
  let cIdx = 0;
  let dIdx = 0;

  while (cIdx < creditors.length && dIdx < debtors.length) {
    const creditor = creditors[cIdx]!;
    const debtor = debtors[dIdx]!;

    const transferAmount = Math.min(creditor.remaining, debtor.remaining);
    if (transferAmount > 0) {
      simplifiedDebts.push({
        fromMemberId: debtor.memberId,
        fromDisplayName: debtor.displayName,
        toMemberId: creditor.memberId,
        toDisplayName: creditor.displayName,
        amountIdr: transferAmount,
      });
    }

    creditor.remaining -= transferAmount;
    debtor.remaining -= transferAmount;

    if (creditor.remaining === 0) cIdx += 1;
    if (debtor.remaining === 0) dIdx += 1;
  }

  return {
    groupId,
    memberBalances,
    simplifiedDebts,
  };
}

export async function getSimplifiedGroupDebts(
  groupId: string,
  executor: QueryExecutor = db
): Promise<GroupDebtsResult> {
  const members = await executor
    .select()
    .from(groupMembers)
    .where(eq(groupMembers.groupId, groupId));

  // 1. Aggregate all non-self splits for active (non-deleted) transactions in this group
  const groupSplits = await executor
    .select({
      creditorMemberId: expenseSplits.creditorMemberId,
      debtorMemberId: expenseSplits.debtorMemberId,
      owedAmountIdr: expenseSplits.owedAmountIdr,
    })
    .from(expenseSplits)
    .innerJoin(transactions, eq(expenseSplits.transactionId, transactions.id))
    .where(
      and(
        eq(expenseSplits.groupId, groupId),
        ne(expenseSplits.creditorMemberId, expenseSplits.debtorMemberId),
        isNull(transactions.deletedAt)
      )
    );

  // 2. Apply all confirmed settlements in this group
  const confirmedSettlements = await executor
    .select({
      fromMemberId: settlements.fromMemberId,
      toMemberId: settlements.toMemberId,
      amountIdr: settlements.amountIdr,
    })
    .from(settlements)
    .where(and(eq(settlements.groupId, groupId), eq(settlements.status, 'confirmed')));

  const debtsResult = calculateGroupBalancesAndDebts(
    groupId,
    members,
    groupSplits,
    confirmedSettlements
  );

  const memberUserIds = Array.from(
    new Set(members.map((m) => m.userId).filter((id): id is string => Boolean(id)))
  );
  if (memberUserIds.length > 0) {
    const userProfiles = await executor
      .select({
        id: users.id,
        avatarUrl: users.avatarUrl,
        paymentAccountInfo: users.paymentAccountInfo,
      })
      .from(users)
      .where(inArray(users.id, memberUserIds));
    const profileByUserId = new Map(userProfiles.map((u) => [u.id, u]));

    for (const balance of debtsResult.memberBalances) {
      const profile = balance.userId ? profileByUserId.get(balance.userId) : undefined;
      balance.avatarUrl = profile?.avatarUrl ?? null;
      balance.paymentAccountInfo = profile?.paymentAccountInfo ?? null;
    }
  } else {
    for (const balance of debtsResult.memberBalances) {
      balance.avatarUrl = null;
      balance.paymentAccountInfo = null;
    }
  }

  return debtsResult;
}

// ============================================================================
// Transaction Detail (with Items, Splits, Receipt, and Payer Payment Account)
// ============================================================================

export async function getTransactionDetail(transactionId: string, viewerUserId: string) {
  const [tx] = await db
    .select()
    .from(transactions)
    .where(and(eq(transactions.id, transactionId), isNull(transactions.deletedAt)))
    .limit(1);

  if (!tx) {
    throw new AppError(404, 'TransactionNotFound', 'Transaksi tidak ditemukan.');
  }

  let viewerMemberId: string | null = null;
  let viewerIsGroupAdmin = false;
  let groupName: string | null = null;
  const membersById = new Map<string, { id: string; userId: string | null; displayName: string }>();

  if (tx.groupId) {
    const [groupRow, allGroupMembers] = await Promise.all([
      db
        .select({ id: groups.id, name: groups.name })
        .from(groups)
        .where(eq(groups.id, tx.groupId))
        .limit(1),
      db
        .select({
          id: groupMembers.id,
          userId: groupMembers.userId,
          displayName: groupMembers.displayName,
          role: groupMembers.role,
          isActive: groupMembers.isActive,
        })
        .from(groupMembers)
        .where(eq(groupMembers.groupId, tx.groupId)),
    ]);

    groupName = groupRow[0]?.name ?? null;
    for (const member of allGroupMembers) {
      membersById.set(member.id, {
        id: member.id,
        userId: member.userId,
        displayName: member.displayName,
      });
      if (member.userId === viewerUserId && member.isActive) {
        viewerMemberId = member.id;
        if (member.role === 'admin') {
          viewerIsGroupAdmin = true;
        }
      }
    }

    if (tx.userId !== viewerUserId && !viewerMemberId) {
      throw new AppError(
        403,
        'Forbidden',
        'Anda tidak memiliki akses ke detail transaksi grup ini.'
      );
    }
  } else if (tx.userId !== viewerUserId) {
    throw new AppError(403, 'Forbidden', 'Anda tidak memiliki akses ke transaksi ini.');
  }

  const [walletRows, categoryRows, payerRows, itemRows, splitRows] = await Promise.all([
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.id, tx.walletId))
      .limit(1),
    tx.categoryId
      ? db
          .select({ id: categories.id, name: categories.name })
          .from(categories)
          .where(eq(categories.id, tx.categoryId))
          .limit(1)
      : Promise.resolve([]),
    db
      .select({
        id: users.id,
        name: users.name,
        paymentAccountInfo: users.paymentAccountInfo,
      })
      .from(users)
      .where(eq(users.id, tx.userId))
      .limit(1),
    db
      .select()
      .from(transactionItems)
      .where(eq(transactionItems.transactionId, tx.id))
      .orderBy(asc(transactionItems.sortOrder), asc(transactionItems.createdAt)),
    db
      .select()
      .from(expenseSplits)
      .where(eq(expenseSplits.transactionId, tx.id)),
  ]);

  const payerUser = payerRows[0];
  let payerMemberId: string | null = splitRows[0]?.creditorMemberId ?? null;
  if (!payerMemberId) {
    for (const m of membersById.values()) {
      if (m.userId === tx.userId) {
        payerMemberId = m.id;
        break;
      }
    }
  }

  const payerDisplayName =
    (payerMemberId ? membersById.get(payerMemberId)?.displayName : null) ??
    payerUser?.name ??
    'Pentalang';

  const payerPaymentAccount: ParsedPaymentAccount = parsePaymentAccountInfo(
    payerUser?.paymentAccountInfo
  );

  const hasSettled = hasSettledDebtorSplit(splitRows);
  const canManage =
    (tx.userId === viewerUserId || viewerIsGroupAdmin) &&
    (tx.type as string) !== 'settlement' &&
    !hasSettled;

  return {
    transaction: {
      id: tx.id,
      userId: tx.userId,
      walletId: tx.walletId,
      toWalletId: tx.toWalletId,
      categoryId: tx.categoryId,
      groupId: tx.groupId,
      type: tx.type,
      totalAmountIdr: tx.totalAmountIdr,
      personalShareIdr: tx.personalShareIdr,
      note: tx.note,
      receiptUrl: tx.receiptUrl,
      source: tx.source,
      idempotencyKey: tx.idempotencyKey,
      occurredAt: tx.occurredAt.toISOString(),
      createdAt: tx.createdAt.toISOString(),
    },
    group: tx.groupId ? { id: tx.groupId, name: groupName ?? 'Grup Kos' } : null,
    wallet: walletRows[0] ? { id: walletRows[0].id, name: walletRows[0].name } : null,
    category: categoryRows[0] ? { id: categoryRows[0].id, name: categoryRows[0].name } : null,
    payer: {
      memberId: payerMemberId,
      displayName: payerDisplayName,
    },
    payerPaymentAccount,
    items: itemRows.map((item) => ({
      id: item.id,
      name: item.name,
      quantity: item.quantity,
      unitPriceIdr: item.unitPriceIdr,
      subtotalIdr: item.subtotalIdr,
      assignedMemberId: item.assignedMemberId,
      assignedMemberName: item.assignedMemberId
        ? (membersById.get(item.assignedMemberId)?.displayName ?? null)
        : null,
      sortOrder: item.sortOrder,
    })),
    splits: splitRows.map((split) => ({
      id: split.id,
      creditorMemberId: split.creditorMemberId,
      creditorName: membersById.get(split.creditorMemberId)?.displayName ?? payerDisplayName,
      debtorMemberId: split.debtorMemberId,
      debtorName: membersById.get(split.debtorMemberId)?.displayName ?? 'Anggota',
      owedAmountIdr: split.owedAmountIdr,
      paidAmountIdr: split.paidAmountIdr,
      status: split.status,
    })),
    viewerMemberId,
    canDelete: canManage,
    canEdit: canManage,
  };
}

// ============================================================================
// Edit / Update Transaction with ACID Reversal & Split Recalculation
// ============================================================================

export interface SplitSettlementState {
  creditorMemberId?: string | null;
  debtorMemberId?: string | null;
  paidAmountIdr: number;
  status: 'unpaid' | 'partial' | 'settled';
}

export function hasSettledDebtorSplit(splits: SplitSettlementState[]): boolean {
  return splits.some((s) => {
    const isPayerOwnShare =
      Boolean(s.creditorMemberId) &&
      Boolean(s.debtorMemberId) &&
      s.creditorMemberId === s.debtorMemberId;
    if (isPayerOwnShare) {
      return false;
    }
    return s.paidAmountIdr > 0 || s.status !== 'unpaid';
  });
}

export function assertTransactionSplitsEditable(
  splits: SplitSettlementState[]
): void {
  if (hasSettledDebtorSplit(splits)) {
    throw new AppError(
      409,
      'TransactionHasSettlements',
      'Transaksi patungan sudah memiliki pelunasan dan tidak dapat diubah'
    );
  }
}

export function computeWalletBalanceUpdateDeltas(input: {
  txType: 'income' | 'expense' | 'transfer' | 'group_split';
  oldWalletId: string;
  newWalletId: string;
  oldToWalletId?: string | null;
  newToWalletId?: string | null;
  oldAmountIdr: number;
  newAmountIdr: number;
}): Map<string, number> {
  const deltas = new Map<string, number>();
  const addDelta = (walletId: string, amount: number) => {
    if (amount === 0) return;
    deltas.set(walletId, (deltas.get(walletId) ?? 0) + amount);
  };

  const reversal = computeWalletBalanceReversal(input.txType, input.oldAmountIdr);
  addDelta(input.oldWalletId, reversal.sourceDeltaIdr);
  if (input.txType === 'transfer' && input.oldToWalletId) {
    addDelta(input.oldToWalletId, reversal.targetDeltaIdr);
  }

  switch (input.txType) {
    case 'expense':
    case 'group_split':
      addDelta(input.newWalletId, -input.newAmountIdr);
      break;
    case 'income':
      addDelta(input.newWalletId, input.newAmountIdr);
      break;
    case 'transfer':
      addDelta(input.newWalletId, -input.newAmountIdr);
      if (input.newToWalletId) {
        addDelta(input.newToWalletId, input.newAmountIdr);
      }
      break;
  }

  for (const [walletId, delta] of deltas.entries()) {
    if (delta === 0) {
      deltas.delete(walletId);
    }
  }
  return deltas;
}

export interface UpdateTransactionInput {
  walletId?: string;
  toWalletId?: string | null;
  categoryId?: string | null;
  totalAmountIdr?: number;
  note?: string | null;
  receiptUrl?: string | null;
  occurredAt?: Date;
  splitMethod?: 'equal' | 'exact';
  participantMemberIds?: string[];
  exactAllocations?: Array<{ memberId: string; amountIdr: number }>;
  items?: SplitItemInput[] | null;
}

export async function updateTransaction(
  transactionId: string,
  actorUserId: string,
  input: UpdateTransactionInput
) {
  return db.transaction(async (tx) => {
    const [txRow] = await tx
      .select()
      .from(transactions)
      .where(and(eq(transactions.id, transactionId), isNull(transactions.deletedAt)))
      .for('update')
      .limit(1);

    if (!txRow) {
      throw new AppError(404, 'TransactionNotFound', 'Catatan transaksi tidak ditemukan.');
    }

    if ((txRow.type as string) === 'settlement') {
      throw new AppError(
        409,
        'SettlementEditNotAllowed',
        'Transaksi pelunasan dikelola melalui alur settlement dan tidak dapat diubah.'
      );
    }

    if (txRow.userId !== actorUserId) {
      if (!txRow.groupId) {
        throw new AppError(403, 'Forbidden', 'Anda tidak memiliki izin mengubah transaksi ini.');
      }

      const [adminMembership] = await tx
        .select({ id: groupMembers.id })
        .from(groupMembers)
        .where(
          and(
            eq(groupMembers.groupId, txRow.groupId),
            eq(groupMembers.userId, actorUserId),
            eq(groupMembers.isActive, true),
            eq(groupMembers.role, 'admin')
          )
        )
        .limit(1);

      if (!adminMembership) {
        throw new AppError(
          403,
          'Forbidden',
          'Hanya pemilik transaksi atau Admin grup yang dapat mengubah transaksi ini.'
        );
      }
    }

    const oldSplits = await tx
      .select()
      .from(expenseSplits)
      .where(eq(expenseSplits.transactionId, txRow.id))
      .for('update');

    assertTransactionSplitsEditable(oldSplits);

    const nextAmountIdr = input.totalAmountIdr ?? txRow.totalAmountIdr;
    assertPositiveSafeInt(nextAmountIdr, 'totalAmountIdr');

    const nextWalletId = input.walletId ?? txRow.walletId;
    const nextToWalletId =
      txRow.type === 'transfer'
        ? (input.toWalletId !== undefined ? input.toWalletId : txRow.toWalletId)
        : null;

    if (txRow.type === 'transfer') {
      if (!nextToWalletId) {
        throw new AppError(400, 'DestinationWalletRequired', 'Dompet tujuan transfer wajib diisi.');
      }
      if (nextToWalletId === nextWalletId) {
        throw new AppError(400, 'SameWalletTransfer', 'Dompet tujuan tidak boleh sama dengan dompet asal.');
      }
    }

    const nextCategoryId = input.categoryId !== undefined ? input.categoryId : txRow.categoryId;
    if (nextCategoryId) {
      const [cat] = await tx
        .select({ id: categories.id, userId: categories.userId })
        .from(categories)
        .where(eq(categories.id, nextCategoryId))
        .limit(1);
      if (!cat || (cat.userId !== null && cat.userId !== txRow.userId)) {
        throw new AppError(404, 'CategoryNotFound', 'Kategori tidak ditemukan.');
      }
    }

    // Lock all involved wallets in deterministic UUID order
    const walletIdsSet = new Set<string>([txRow.walletId, nextWalletId]);
    if (txRow.toWalletId) walletIdsSet.add(txRow.toWalletId);
    if (nextToWalletId) walletIdsSet.add(nextToWalletId);
    const sortedWalletIds = Array.from(walletIdsSet).sort();

    const lockedWalletsById = new Map<string, typeof wallets.$inferSelect>();
    for (const wId of sortedWalletIds) {
      const [locked] = await tx
        .select()
        .from(wallets)
        .where(eq(wallets.id, wId))
        .for('update')
        .limit(1);
      if (locked) {
        lockedWalletsById.set(wId, locked);
      }
    }

    const nextSourceWallet = lockedWalletsById.get(nextWalletId);
    if (!nextSourceWallet || nextSourceWallet.userId !== txRow.userId || nextSourceWallet.isArchived) {
      throw new AppError(404, 'WalletNotFound', 'Dompet transaksi tidak ditemukan atau sudah diarsipkan.');
    }

    if (txRow.type === 'transfer' && nextToWalletId) {
      const nextTargetWallet = lockedWalletsById.get(nextToWalletId);
      if (!nextTargetWallet || nextTargetWallet.userId !== txRow.userId || nextTargetWallet.isArchived) {
        throw new AppError(404, 'DestinationWalletNotFound', 'Dompet tujuan tidak ditemukan.');
      }
    }

    const balanceDeltas = computeWalletBalanceUpdateDeltas({
      txType: txRow.type,
      oldWalletId: txRow.walletId,
      newWalletId: nextWalletId,
      oldToWalletId: txRow.toWalletId,
      newToWalletId: nextToWalletId,
      oldAmountIdr: txRow.totalAmountIdr,
      newAmountIdr: nextAmountIdr,
    });

    const now = new Date();
    const updatedBalances = new Map<string, number>();
    for (const [wId, walletRow] of lockedWalletsById.entries()) {
      const delta = balanceDeltas.get(wId) ?? 0;
      if (delta !== 0) {
        const nextBalance = walletRow.balanceIdr + delta;
        await tx
          .update(wallets)
          .set({ balanceIdr: nextBalance, updatedAt: now })
          .where(eq(wallets.id, wId));
        updatedBalances.set(wId, nextBalance);
      } else {
        updatedBalances.set(wId, walletRow.balanceIdr);
      }
    }

    const nextNote =
      input.note !== undefined ? (input.note?.trim() ? input.note.trim() : null) : txRow.note;
    const nextReceiptUrl =
      input.receiptUrl !== undefined ? input.receiptUrl : txRow.receiptUrl;
    const nextOccurredAt = input.occurredAt ?? txRow.occurredAt;

    let nextPersonalShareIdr =
      txRow.type === 'income' || txRow.type === 'transfer' ? 0 : nextAmountIdr;
    let nextSplitsRows: typeof oldSplits = [];

    if (txRow.type === 'group_split') {
      if (!txRow.groupId) {
        throw new AppError(400, 'GroupRequired', 'groupId tidak ditemukan pada transaksi patungan.');
      }

      const [existingPayerMember] = await tx
        .select()
        .from(groupMembers)
        .where(
          and(
            eq(groupMembers.groupId, txRow.groupId),
            eq(groupMembers.userId, txRow.userId),
            eq(groupMembers.isActive, true)
          )
        )
        .limit(1);

      const payerMemberId =
        existingPayerMember?.id ?? oldSplits[0]?.creditorMemberId ?? null;

      if (!payerMemberId) {
        throw new AppError(403, 'NotGroupMember', 'Pentalang transaksi bukan anggota aktif grup.');
      }

      let resolvedItems: SplitItemInput[];
      if (input.items === null) {
        resolvedItems = [];
      } else if (input.items !== undefined) {
        resolvedItems = input.items;
      } else {
        const existingItems = await tx
          .select()
          .from(transactionItems)
          .where(eq(transactionItems.transactionId, txRow.id))
          .orderBy(asc(transactionItems.sortOrder), asc(transactionItems.createdAt));
        resolvedItems = existingItems.map((item) => ({
          name: item.name,
          quantity: item.quantity,
          unitPriceIdr: item.unitPriceIdr,
          subtotalIdr: item.subtotalIdr,
          assignedMemberId: item.assignedMemberId,
        }));
      }

      const resolvedSplitMethod: 'equal' | 'exact' =
        input.splitMethod ?? (input.exactAllocations ? 'exact' : 'equal');

      let equalParticipants = input.participantMemberIds;
      if (resolvedSplitMethod === 'equal' && (!equalParticipants || equalParticipants.length === 0)) {
        const inferredSet = new Set<string>(oldSplits.map((s) => s.debtorMemberId));
        if (txRow.personalShareIdr > 0) {
          inferredSet.add(payerMemberId);
        }
        for (const item of resolvedItems) {
          if (item.assignedMemberId) {
            inferredSet.add(item.assignedMemberId);
          }
        }
        if (inferredSet.size === 0) {
          inferredSet.add(payerMemberId);
        }
        equalParticipants = Array.from(inferredSet);
      }

      const targetMemberIds =
        resolvedSplitMethod === 'equal'
          ? (equalParticipants ?? [payerMemberId])
          : (input.exactAllocations ?? []).map((a) => a.memberId);

      const assignedMemberIds = resolvedItems
        .map((item) => item.assignedMemberId)
        .filter((id): id is string => typeof id === 'string' && id.length > 0);

      const uniqueTargetIds = Array.from(new Set([...targetMemberIds, ...assignedMemberIds]));
      if (uniqueTargetIds.length === 0) {
        throw new AppError(400, 'EmptyParticipants', 'Minimal harus ada 1 peserta patungan.');
      }

      const validMembers = await tx
        .select({ id: groupMembers.id })
        .from(groupMembers)
        .where(
          and(
            eq(groupMembers.groupId, txRow.groupId),
            eq(groupMembers.isActive, true),
            inArray(groupMembers.id, uniqueTargetIds)
          )
        );

      if (validMembers.length !== uniqueTargetIds.length) {
        throw new AppError(
          400,
          'InvalidGroupParticipants',
          'Sebagian peserta atau penerima item bukan anggota aktif dari grup ini.'
        );
      }

      const computed =
        resolvedSplitMethod === 'equal'
          ? resolvedItems.length > 0
            ? computeItemizedSplits({
                totalAmountIdr: nextAmountIdr,
                payerMemberId,
                participantMemberIds: equalParticipants!,
                items: resolvedItems,
              })
            : computeSplits({
                splitMethod: 'equal',
                totalAmountIdr: nextAmountIdr,
                payerMemberId,
                participantMemberIds: equalParticipants!,
              })
          : computeSplits({
              splitMethod: 'exact',
              totalAmountIdr: nextAmountIdr,
              payerMemberId,
              exactAllocations: input.exactAllocations ?? [],
            });

      nextPersonalShareIdr = computed.personalShareIdr;

      // Replace transaction items
      await tx.delete(transactionItems).where(eq(transactionItems.transactionId, txRow.id));
      if (resolvedItems.length > 0) {
        await tx.insert(transactionItems).values(
          resolvedItems.map((item, idx) => ({
            transactionId: txRow.id,
            name: item.name,
            quantity: item.quantity,
            unitPriceIdr: item.unitPriceIdr,
            subtotalIdr: item.subtotalIdr,
            assignedMemberId: item.assignedMemberId ?? null,
            sortOrder: idx,
          }))
        );
      }

      // Replace unpaid splits
      await tx.delete(expenseSplits).where(eq(expenseSplits.transactionId, txRow.id));
      const splitsToInsert = computed.splits
        .filter((s) => s.memberId !== payerMemberId && s.amountIdr > 0)
        .map((s) => ({
          transactionId: txRow.id,
          groupId: txRow.groupId!,
          creditorMemberId: payerMemberId,
          debtorMemberId: s.memberId,
          owedAmountIdr: s.amountIdr,
          paidAmountIdr: 0,
          status: 'unpaid' as const,
        }));

      if (splitsToInsert.length > 0) {
        nextSplitsRows = await tx.insert(expenseSplits).values(splitsToInsert).returning();
      }
    }

    const [updatedTx] = await tx
      .update(transactions)
      .set({
        walletId: nextWalletId,
        toWalletId: nextToWalletId,
        categoryId: nextCategoryId,
        totalAmountIdr: nextAmountIdr,
        personalShareIdr: nextPersonalShareIdr,
        note: nextNote,
        receiptUrl: nextReceiptUrl,
        occurredAt: nextOccurredAt,
      })
      .where(eq(transactions.id, txRow.id))
      .returning();

    return {
      transaction: updatedTx!,
      splits: nextSplitsRows,
      walletBalanceIdr: updatedBalances.get(nextWalletId) ?? nextSourceWallet.balanceIdr,
    };
  });
}

// ============================================================================
// Soft-Delete Transaction with ACID Reversal
// ============================================================================

export function assertTransactionSplitsDeletable(
  splits: SplitSettlementState[]
): void {
  if (hasSettledDebtorSplit(splits)) {
    throw new AppError(
      409,
      'TransactionHasSettlements',
      'Transaksi patungan sudah memiliki pelunasan dan tidak dapat dihapus'
    );
  }
}

export function computeWalletBalanceReversal(
  txType: 'income' | 'expense' | 'transfer' | 'group_split',
  totalAmountIdr: number
): { sourceDeltaIdr: number; targetDeltaIdr: number } {
  switch (txType) {
    case 'expense':
    case 'group_split':
      return { sourceDeltaIdr: totalAmountIdr, targetDeltaIdr: 0 };
    case 'income':
      return { sourceDeltaIdr: -totalAmountIdr, targetDeltaIdr: 0 };
    case 'transfer':
      return { sourceDeltaIdr: totalAmountIdr, targetDeltaIdr: -totalAmountIdr };
  }
}

export function computeGoalStateAfterContributionReversal(
  goal: {
    currentAmountIdr: number;
    targetAmountIdr: number;
    status: 'not_started' | 'in_progress' | 'completed' | 'paused';
  },
  reversedContributionIdr: number
): {
  currentAmountIdr: number;
  status: 'not_started' | 'in_progress' | 'completed' | 'paused';
} {
  const nextAmountIdr = Math.max(0, goal.currentAmountIdr - reversedContributionIdr);
  let nextStatus = goal.status;
  if (
    goal.status === 'completed' &&
    goal.targetAmountIdr > 0 &&
    nextAmountIdr < goal.targetAmountIdr
  ) {
    nextStatus = nextAmountIdr > 0 ? 'in_progress' : 'not_started';
  }
  return {
    currentAmountIdr: nextAmountIdr,
    status: nextStatus,
  };
}

export interface DeleteTransactionResult {
  deletedTransactionId: string;
  reversedWalletId: string;
  walletBalanceIdr: number;
  reversedToWalletId: string | null;
  toWalletBalanceIdr: number | null;
  reopenedBillMonthKey: string | null;
  adjustedGoalId: string | null;
  message: string;
}

export async function deleteTransaction(
  transactionId: string,
  actorUserId: string
): Promise<DeleteTransactionResult> {
  return db.transaction(async (tx) => {
    const [txRow] = await tx
      .select()
      .from(transactions)
      .where(and(eq(transactions.id, transactionId), isNull(transactions.deletedAt)))
      .for('update')
      .limit(1);

    if (!txRow) {
      throw new AppError(404, 'TransactionNotFound', 'Catatan transaksi tidak ditemukan.');
    }

    if (txRow.userId !== actorUserId) {
      if (!txRow.groupId) {
        throw new AppError(403, 'Forbidden', 'Anda tidak memiliki izin menghapus transaksi ini.');
      }

      const [adminMembership] = await tx
        .select({ id: groupMembers.id })
        .from(groupMembers)
        .where(
          and(
            eq(groupMembers.groupId, txRow.groupId),
            eq(groupMembers.userId, actorUserId),
            eq(groupMembers.isActive, true),
            eq(groupMembers.role, 'admin')
          )
        )
        .limit(1);

      if (!adminMembership) {
        throw new AppError(
          403,
          'Forbidden',
          'Hanya pemilik transaksi atau Admin grup yang dapat menghapus transaksi ini.'
        );
      }
    }

    if ((txRow.type as string) === 'settlement') {
      throw new AppError(
        409,
        'SettlementDeleteNotAllowed',
        'Transaksi pelunasan dikelola melalui alur settlement dan tidak dapat dihapus langsung.'
      );
    }

    // Check & clean splits + itemized rows
    const splitRows = await tx
      .select({
        id: expenseSplits.id,
        creditorMemberId: expenseSplits.creditorMemberId,
        debtorMemberId: expenseSplits.debtorMemberId,
        paidAmountIdr: expenseSplits.paidAmountIdr,
        status: expenseSplits.status,
      })
      .from(expenseSplits)
      .where(eq(expenseSplits.transactionId, txRow.id))
      .for('update');

    assertTransactionSplitsDeletable(splitRows);

    if (splitRows.length > 0) {
      await tx.delete(expenseSplits).where(eq(expenseSplits.transactionId, txRow.id));
    }
    await tx.delete(transactionItems).where(eq(transactionItems.transactionId, txRow.id));

    // Lock & reverse wallet balance(s) in deterministic UUID order to prevent deadlocks
    const { sourceDeltaIdr, targetDeltaIdr } = computeWalletBalanceReversal(
      txRow.type,
      txRow.totalAmountIdr
    );

    const hasTargetWallet = txRow.type === 'transfer' && Boolean(txRow.toWalletId);
    const walletIdsToLock = hasTargetWallet && txRow.toWalletId
      ? [txRow.walletId, txRow.toWalletId].sort()
      : [txRow.walletId];

    const lockedWalletsById = new Map<string, typeof wallets.$inferSelect>();
    for (const wId of walletIdsToLock) {
      const [locked] = await tx
        .select()
        .from(wallets)
        .where(eq(wallets.id, wId))
        .for('update')
        .limit(1);
      if (locked) {
        lockedWalletsById.set(wId, locked);
      }
    }

    const sourceWallet = lockedWalletsById.get(txRow.walletId);
    if (!sourceWallet) {
      throw new AppError(404, 'WalletNotFound', 'Dompet transaksi tidak ditemukan.');
    }

    const now = new Date();
    const [updatedSource] = await tx
      .update(wallets)
      .set({
        balanceIdr: sourceWallet.balanceIdr + sourceDeltaIdr,
        updatedAt: now,
      })
      .where(eq(wallets.id, sourceWallet.id))
      .returning();

    let reversedToWalletId: string | null = null;
    let toWalletBalanceIdr: number | null = null;
    if (hasTargetWallet && txRow.toWalletId && targetDeltaIdr !== 0) {
      const targetWallet = lockedWalletsById.get(txRow.toWalletId);
      if (targetWallet) {
        const [updatedTarget] = await tx
          .update(wallets)
          .set({
            balanceIdr: targetWallet.balanceIdr + targetDeltaIdr,
            updatedAt: now,
          })
          .where(eq(wallets.id, targetWallet.id))
          .returning();
        reversedToWalletId = targetWallet.id;
        toWalletBalanceIdr = updatedTarget!.balanceIdr;
      }
    }

    // Reopen linked recurring bill payment if any
    let reopenedBillMonthKey: string | null = null;
    const linkedBillPayments = await tx
      .select({ id: billPayments.id, monthKey: billPayments.monthKey })
      .from(billPayments)
      .where(eq(billPayments.transactionId, txRow.id))
      .for('update');

    if (linkedBillPayments.length > 0) {
      reopenedBillMonthKey = linkedBillPayments[0]!.monthKey;
      await tx.delete(billPayments).where(eq(billPayments.transactionId, txRow.id));
    }

    // Reverse linked financial goal contribution(s) if any
    let adjustedGoalId: string | null = null;
    const linkedContributions = await tx
      .select({
        id: goalContributions.id,
        goalId: goalContributions.goalId,
        amountIdr: goalContributions.amountIdr,
      })
      .from(goalContributions)
      .where(eq(goalContributions.transactionId, txRow.id))
      .for('update');

    for (const contrib of linkedContributions) {
      const [goalRow] = await tx
        .select()
        .from(financialGoals)
        .where(eq(financialGoals.id, contrib.goalId))
        .for('update')
        .limit(1);

      if (goalRow) {
        const nextGoalState = computeGoalStateAfterContributionReversal(
          {
            currentAmountIdr: goalRow.currentAmountIdr,
            targetAmountIdr: goalRow.targetAmountIdr,
            status: goalRow.status,
          },
          contrib.amountIdr
        );
        await tx
          .update(financialGoals)
          .set({
            currentAmountIdr: nextGoalState.currentAmountIdr,
            status: nextGoalState.status,
            updatedAt: now,
          })
          .where(eq(financialGoals.id, goalRow.id));
        adjustedGoalId = goalRow.id;
      }
      await tx.delete(goalContributions).where(eq(goalContributions.id, contrib.id));
    }

    // Soft-delete transaction row
    await tx
      .update(transactions)
      .set({ deletedAt: now })
      .where(eq(transactions.id, txRow.id));

    return {
      deletedTransactionId: txRow.id,
      reversedWalletId: sourceWallet.id,
      walletBalanceIdr: updatedSource!.balanceIdr,
      reversedToWalletId,
      toWalletBalanceIdr,
      reopenedBillMonthKey,
      adjustedGoalId,
      message: 'Catatan transaksi berhasil dihapus dan saldo dompet telah dikembalikan.',
    };
  });
}

// ============================================================================
// Soft-Leave Group (Reject if net balance != Rp0)
// ============================================================================

export async function softLeaveGroup(groupId: string, userId: string) {
  return db.transaction(async (tx) => {
    const [group] = await tx
      .select({ id: groups.id })
      .from(groups)
      .where(and(eq(groups.id, groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
      .limit(1);

    if (!group) {
      throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
    }

    const [member] = await tx
      .select()
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, groupId),
          eq(groupMembers.userId, userId),
          eq(groupMembers.isActive, true)
        )
      )
      .for('update')
      .limit(1);

    if (!member) {
      throw new AppError(404, 'NotGroupMember', 'Anda bukan anggota aktif dari grup ini.');
    }

    const debts = await getSimplifiedGroupDebts(groupId, tx);
    const myBalance =
      debts.memberBalances.find((m) => m.memberId === member.id)?.netBalanceIdr ?? 0;

    if (myBalance !== 0) {
      throw new AppError(
        409,
        'UnsettledGroupBalance',
        `Tidak dapat keluar dari grup karena saldo Anda belum Rp0 (saldo saat ini: Rp${myBalance}).`
      );
    }

    const [updatedMember] = await tx
      .update(groupMembers)
      .set({
        isActive: false,
        leftAt: new Date(),
      })
      .where(eq(groupMembers.id, member.id))
      .returning();

    return updatedMember!;
  });
}

// ============================================================================
// Admin Group Management & Group Deletion (Strict Rp0 & Zero-History Guards)
// ============================================================================

export function assertGroupAdminAccess(input: {
  callerMember: { isActive: boolean; role: 'admin' | 'member' } | null | undefined;
  callerUserId: string;
  groupCreatedByUserId: string;
}): void {
  const { callerMember, callerUserId, groupCreatedByUserId } = input;
  if (!callerMember || !callerMember.isActive) {
    throw new AppError(403, 'GroupAdminRequired', 'Hanya Admin grup aktif yang dapat melakukan aksi ini.');
  }
  const isAdmin = callerMember.role === 'admin' || callerUserId === groupCreatedByUserId;
  if (!isAdmin) {
    throw new AppError(403, 'GroupAdminRequired', 'Hanya Admin grup yang dapat melakukan aksi ini.');
  }
}

export function assertGroupMemberRemovable(input: {
  isSelf: boolean;
  netBalanceIdr: number;
  hasPendingSettlement: boolean;
}): void {
  if (input.isSelf) {
    throw new AppError(
      400,
      'CannotRemoveSelf',
      'Admin tidak dapat menghapus dirinya sendiri. Gunakan Keluar dari Grup atau Hapus Grup.'
    );
  }
  if (input.netBalanceIdr !== 0 || input.hasPendingSettlement) {
    throw new AppError(
      409,
      'UnsettledGroupBalance',
      'Anggota masih memiliki saldo utang/piutang aktif di grup ini.'
    );
  }
}

export function assertGroupDeletable(input: {
  memberBalances: Array<{ netBalanceIdr: number }>;
  hasUnpaidSplits: boolean;
  hasPendingSettlements: boolean;
}): void {
  const hasNonZeroBalance = input.memberBalances.some((m) => m.netBalanceIdr !== 0);
  if (hasNonZeroBalance || input.hasUnpaidSplits || input.hasPendingSettlements) {
    throw new AppError(
      409,
      'UnsettledGroupBalance',
      'Grup tidak dapat dihapus karena masih ada utang/piutang yang belum lunas.'
    );
  }
}

export interface GroupMemberManagementItem {
  memberId: string;
  groupId: string;
  userId: string | null;
  displayName: string;
  role: 'admin' | 'member';
  isGuest: boolean;
  isActive: boolean;
  status: 'active' | 'pending' | 'inactive';
  avatarUrl: string | null;
  netBalanceIdr: number;
  joinedAt: string;
  leftAt: string | null;
}

export async function getGroupMembersForManagement(
  groupId: string,
  callerUserId: string
): Promise<{ groupId: string; members: GroupMemberManagementItem[] }> {
  const [group] = await db
    .select({ id: groups.id, createdByUserId: groups.createdByUserId })
    .from(groups)
    .where(and(eq(groups.id, groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
    .limit(1);

  if (!group) {
    throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
  }

  const [callerMember] = await db
    .select({ isActive: groupMembers.isActive, role: groupMembers.role })
    .from(groupMembers)
    .where(
      and(
        eq(groupMembers.groupId, groupId),
        eq(groupMembers.userId, callerUserId),
        eq(groupMembers.isActive, true)
      )
    )
    .limit(1);

  assertGroupAdminAccess({
    callerMember,
    callerUserId,
    groupCreatedByUserId: group.createdByUserId,
  });

  const [allMembers, debts] = await Promise.all([
    db
      .select()
      .from(groupMembers)
      .where(and(eq(groupMembers.groupId, groupId), eq(groupMembers.isRemovedByAdmin, false)))
      .orderBy(desc(groupMembers.isActive), asc(groupMembers.joinedAt)),
    getSimplifiedGroupDebts(groupId),
  ]);

  const balanceByMemberId = new Map(
    debts.memberBalances.map((b) => [b.memberId, b])
  );

  const items: GroupMemberManagementItem[] = allMembers.map((member) => {
    const balanceEntry = balanceByMemberId.get(member.id);
    return {
      memberId: member.id,
      groupId: member.groupId,
      userId: member.userId,
      displayName: member.displayName,
      role: member.role,
      isGuest: member.isGuest,
      isActive: member.isActive,
      status: member.isActive ? 'active' : 'inactive',
      avatarUrl: balanceEntry?.avatarUrl ?? null,
      netBalanceIdr: balanceEntry?.netBalanceIdr ?? 0,
      joinedAt: member.joinedAt.toISOString(),
      leftAt: member.leftAt ? member.leftAt.toISOString() : null,
    };
  });

  return { groupId, members: items };
}

export async function removeGroupMemberByAdmin(
  groupId: string,
  memberId: string,
  adminUserId: string
): Promise<{ memberId: string; action: 'deleted' | 'deactivated' }> {
  return db.transaction(async (tx) => {
    const [group] = await tx
      .select({ id: groups.id, createdByUserId: groups.createdByUserId })
      .from(groups)
      .where(and(eq(groups.id, groupId), eq(groups.isArchived, false), isNull(groups.deletedAt)))
      .limit(1);

    if (!group) {
      throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
    }

    const [callerMember] = await tx
      .select({ id: groupMembers.id, isActive: groupMembers.isActive, role: groupMembers.role })
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, groupId),
          eq(groupMembers.userId, adminUserId),
          eq(groupMembers.isActive, true)
        )
      )
      .limit(1);

    assertGroupAdminAccess({
      callerMember,
      callerUserId: adminUserId,
      groupCreatedByUserId: group.createdByUserId,
    });

    const [targetMember] = await tx
      .select()
      .from(groupMembers)
      .where(and(eq(groupMembers.id, memberId), eq(groupMembers.groupId, groupId)))
      .for('update')
      .limit(1);

    if (!targetMember) {
      throw new AppError(404, 'MemberNotFound', 'Anggota grup tidak ditemukan.');
    }

    const [debts, pendingSettlementRow] = await Promise.all([
      getSimplifiedGroupDebts(groupId, tx),
      tx
        .select({ id: settlements.id })
        .from(settlements)
        .where(
          and(
            eq(settlements.groupId, groupId),
            eq(settlements.status, 'pending'),
            or(
              eq(settlements.fromMemberId, memberId),
              eq(settlements.toMemberId, memberId)
            )
          )
        )
        .limit(1),
    ]);

    const targetBalance =
      debts.memberBalances.find((m) => m.memberId === memberId)?.netBalanceIdr ?? 0;

    assertGroupMemberRemovable({
      isSelf: targetMember.userId !== null && targetMember.userId === adminUserId,
      netBalanceIdr: targetBalance,
      hasPendingSettlement: pendingSettlementRow.length > 0,
    });

    const [splitRef, settlementRef, itemRef, txRef] = await Promise.all([
      tx
        .select({ id: expenseSplits.id })
        .from(expenseSplits)
        .where(
          and(
            eq(expenseSplits.groupId, groupId),
            or(
              eq(expenseSplits.creditorMemberId, memberId),
              eq(expenseSplits.debtorMemberId, memberId)
            )
          )
        )
        .limit(1),
      tx
        .select({ id: settlements.id })
        .from(settlements)
        .where(
          and(
            eq(settlements.groupId, groupId),
            or(
              eq(settlements.fromMemberId, memberId),
              eq(settlements.toMemberId, memberId)
            )
          )
        )
        .limit(1),
      tx
        .select({ id: transactionItems.id })
        .from(transactionItems)
        .innerJoin(transactions, eq(transactionItems.transactionId, transactions.id))
        .where(
          and(
            eq(transactions.groupId, groupId),
            eq(transactionItems.assignedMemberId, memberId)
          )
        )
        .limit(1),
      targetMember.userId
        ? tx
            .select({ id: transactions.id })
            .from(transactions)
            .where(
              and(
                eq(transactions.groupId, groupId),
                eq(transactions.userId, targetMember.userId)
              )
            )
            .limit(1)
        : Promise.resolve([]),
    ]);

    const hasHistory =
      splitRef.length > 0 ||
      settlementRef.length > 0 ||
      itemRef.length > 0 ||
      txRef.length > 0;

    if (!hasHistory) {
      await tx.delete(groupMembers).where(eq(groupMembers.id, memberId));
      return { memberId, action: 'deleted' };
    }

    await tx
      .update(groupMembers)
      .set({
        isActive: false,
        isRemovedByAdmin: true,
        leftAt: targetMember.leftAt ?? new Date(),
      })
      .where(eq(groupMembers.id, memberId));

    return { memberId, action: 'deactivated' };
  });
}

export async function deleteGroupByAdmin(
  groupId: string,
  adminUserId: string
): Promise<{ deleted: true; groupId: string; deletedAt: string }> {
  return db.transaction(async (tx) => {
    const [group] = await tx
      .select({ id: groups.id, createdByUserId: groups.createdByUserId })
      .from(groups)
      .where(and(eq(groups.id, groupId), isNull(groups.deletedAt)))
      .for('update')
      .limit(1);

    if (!group) {
      throw new AppError(404, 'GroupNotFound', 'Grup tidak ditemukan.');
    }

    const [callerMember] = await tx
      .select({ id: groupMembers.id, isActive: groupMembers.isActive, role: groupMembers.role })
      .from(groupMembers)
      .where(
        and(
          eq(groupMembers.groupId, groupId),
          eq(groupMembers.userId, adminUserId),
          eq(groupMembers.isActive, true)
        )
      )
      .limit(1);

    assertGroupAdminAccess({
      callerMember,
      callerUserId: adminUserId,
      groupCreatedByUserId: group.createdByUserId,
    });

    const [debts, unpaidSplitRow, pendingSettlementRow] = await Promise.all([
      getSimplifiedGroupDebts(groupId, tx),
      tx
        .select({ id: expenseSplits.id })
        .from(expenseSplits)
        .innerJoin(transactions, eq(expenseSplits.transactionId, transactions.id))
        .where(
          and(
            eq(expenseSplits.groupId, groupId),
            isNull(transactions.deletedAt),
            ne(expenseSplits.status, 'settled')
          )
        )
        .limit(1),
      tx
        .select({ id: settlements.id })
        .from(settlements)
        .where(and(eq(settlements.groupId, groupId), eq(settlements.status, 'pending')))
        .limit(1),
    ]);

    assertGroupDeletable({
      memberBalances: debts.memberBalances,
      hasUnpaidSplits: unpaidSplitRow.length > 0,
      hasPendingSettlements: pendingSettlementRow.length > 0,
    });

    const now = new Date();
    await tx
      .update(groups)
      .set({
        deletedAt: now,
        isArchived: true,
        updatedAt: now,
      })
      .where(eq(groups.id, groupId));

    await tx
      .update(groupMembers)
      .set({
        isActive: false,
        leftAt: now,
      })
      .where(and(eq(groupMembers.groupId, groupId), eq(groupMembers.isActive, true)));

    return {
      deleted: true,
      groupId,
      deletedAt: now.toISOString(),
    };
  });
}
