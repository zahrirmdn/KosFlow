export interface SplitPreviewItem {
  name: string;
  subtotalIdr: number;
  assignedMemberId: string | null;
}

export interface MemberSharePreview {
  memberId: string;
  grossIdr: number;
  finalIdr: number;
}

export interface SplitPreviewResult {
  shares: MemberSharePreview[];
  payerShareIdr: number;
  receivableIdr: number;
}

export function computeEqualSplitsPreview(input: {
  totalAmountIdr: number;
  payerMemberId: string;
  participantMemberIds: string[];
}): SplitPreviewResult {
  if (input.totalAmountIdr <= 0 || input.participantMemberIds.length === 0) {
    return { shares: [], payerShareIdr: 0, receivableIdr: 0 };
  }

  const count = input.participantMemberIds.length;
  const base = Math.floor(input.totalAmountIdr / count);
  const remainder = input.totalAmountIdr - base * count;
  const remainderReceiverId = input.participantMemberIds.includes(input.payerMemberId)
    ? input.payerMemberId
    : input.participantMemberIds[0]!;

  const shares: MemberSharePreview[] = input.participantMemberIds.map((memberId) => {
    const amount = memberId === remainderReceiverId ? base + remainder : base;
    return { memberId, grossIdr: amount, finalIdr: amount };
  });

  const payerShareIdr =
    shares.find((s) => s.memberId === input.payerMemberId)?.finalIdr ?? 0;

  return {
    shares,
    payerShareIdr,
    receivableIdr: Math.max(0, input.totalAmountIdr - payerShareIdr),
  };
}

/**
 * Mirrors backend `computeItemizedSplits` in `backend/src/services/expense.service.ts`:
 * - `assignedMemberId === null` (`Patungan`): shared pool divided equally across `participantMemberIds`.
 * - `assignedMemberId !== null` (`Khusus`): charged 100% to that member.
 * - `totalAmountIdr` vs `grossTotal` adjustment (discount or extra fees) is distributed proportionally
 *   using BigInt integer arithmetic with rounding remainder assigned to the payer.
 */
export function computeItemizedSplitsPreview(input: {
  totalAmountIdr: number;
  payerMemberId: string;
  participantMemberIds: string[];
  items: SplitPreviewItem[];
}): SplitPreviewResult {
  if (input.totalAmountIdr <= 0 || input.participantMemberIds.length === 0) {
    return { shares: [], payerShareIdr: 0, receivableIdr: 0 };
  }

  const validItems = input.items.filter((it) => it.subtotalIdr > 0);
  const hasAssignedItem = validItems.some((it) => Boolean(it.assignedMemberId));

  if (validItems.length === 0 || !hasAssignedItem) {
    return computeEqualSplitsPreview({
      totalAmountIdr: input.totalAmountIdr,
      payerMemberId: input.payerMemberId,
      participantMemberIds: input.participantMemberIds,
    });
  }

  const participantSet = new Set(input.participantMemberIds);
  const remainderReceiverId = participantSet.has(input.payerMemberId)
    ? input.payerMemberId
    : input.participantMemberIds[0]!;

  const grossMap = new Map<string, number>();
  for (const id of input.participantMemberIds) {
    grossMap.set(id, 0);
  }

  let sharedPoolIdr = 0;
  for (const item of validItems) {
    if (item.assignedMemberId) {
      grossMap.set(
        item.assignedMemberId,
        (grossMap.get(item.assignedMemberId) ?? 0) + item.subtotalIdr
      );
    } else {
      sharedPoolIdr += item.subtotalIdr;
    }
  }

  if (sharedPoolIdr > 0) {
    const count = input.participantMemberIds.length;
    const base = Math.floor(sharedPoolIdr / count);
    const rem = sharedPoolIdr - base * count;
    for (const id of input.participantMemberIds) {
      const share = id === remainderReceiverId ? base + rem : base;
      grossMap.set(id, (grossMap.get(id) ?? 0) + share);
    }
  }

  let grossTotal = 0;
  for (const val of grossMap.values()) {
    grossTotal += val;
  }

  if (grossTotal <= 0) {
    return computeEqualSplitsPreview({
      totalAmountIdr: input.totalAmountIdr,
      payerMemberId: input.payerMemberId,
      participantMemberIds: input.participantMemberIds,
    });
  }

  const finalMap = new Map<string, number>();
  if (grossTotal === input.totalAmountIdr) {
    for (const [id, gross] of grossMap.entries()) {
      finalMap.set(id, gross);
    }
  } else {
    const totalBig = BigInt(input.totalAmountIdr);
    const grossTotalBig = BigInt(grossTotal);
    let allocated = 0;

    for (const [id, gross] of grossMap.entries()) {
      const scaled = gross > 0 ? Number((BigInt(gross) * totalBig) / grossTotalBig) : 0;
      finalMap.set(id, scaled);
      allocated += scaled;
    }

    const remainder = input.totalAmountIdr - allocated;
    if (remainder !== 0) {
      const target = finalMap.has(input.payerMemberId)
        ? input.payerMemberId
        : remainderReceiverId;
      finalMap.set(target, (finalMap.get(target) ?? 0) + remainder);
    }
  }

  const shares: MemberSharePreview[] = Array.from(grossMap.entries()).map(([memberId, grossIdr]) => ({
    memberId,
    grossIdr,
    finalIdr: finalMap.get(memberId) ?? 0,
  }));

  const payerShareIdr = finalMap.get(input.payerMemberId) ?? 0;
  return {
    shares,
    payerShareIdr,
    receivableIdr: Math.max(0, input.totalAmountIdr - payerShareIdr),
  };
}
