import { and, asc, eq, inArray, ne, sql } from 'drizzle-orm';
import { db, type Database, type DbTransaction } from '../db/index.js';
import {
  categories,
  expenseSplits,
  groupMembers,
  groups,
  settlements,
  transactions,
  wallets,
} from '../db/schema.js';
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
  source: 'app' | 'shortcut';
  idempotencyKey?: string | null;
  occurredAt?: Date;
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
            eq(transactions.idempotencyKey, input.idempotencyKey)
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
      .where(and(eq(groups.id, input.groupId), eq(groups.isArchived, false)))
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

    // 5. Validate all target participant members are active members of the group
    const targetMemberIds =
      input.splitMethod === 'equal'
        ? input.participantMemberIds
        : input.exactAllocations.map((a) => a.memberId);

    const uniqueTargetIds = Array.from(new Set(targetMemberIds));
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
        'Sebagian peserta bukan anggota aktif dari grup ini.'
      );
    }

    // 6. Compute deterministic splits
    const computed =
      input.splitMethod === 'equal'
        ? computeSplits({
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

    // 8. Insert transaction with separate personalShareIdr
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
        source: input.source,
        idempotencyKey: input.idempotencyKey ?? null,
        occurredAt: input.occurredAt ?? new Date(),
      })
      .returning();

    // 9. Insert expense_splits rows
    const splitValues = computed.splits.map((item) => {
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

    const createdSplits = await tx.insert(expenseSplits).values(splitValues).returning();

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

  // 1. Aggregate all non-self splits in this group
  const groupSplits = await executor
    .select({
      creditorMemberId: expenseSplits.creditorMemberId,
      debtorMemberId: expenseSplits.debtorMemberId,
      owedAmountIdr: expenseSplits.owedAmountIdr,
    })
    .from(expenseSplits)
    .where(
      and(
        eq(expenseSplits.groupId, groupId),
        ne(expenseSplits.creditorMemberId, expenseSplits.debtorMemberId)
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

  return calculateGroupBalancesAndDebts(groupId, members, groupSplits, confirmedSettlements);
}

// ============================================================================
// Soft-Leave Group (Reject if net balance != Rp0)
// ============================================================================

export async function softLeaveGroup(groupId: string, userId: string) {
  return db.transaction(async (tx) => {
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
