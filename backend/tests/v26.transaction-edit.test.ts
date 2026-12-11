import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  assertTransactionSplitsEditable,
  computeItemizedSplits,
  computeWalletBalanceUpdateDeltas,
} from '../src/services/expense.service.js';
import { UpdateTransactionSchema } from '../src/validators/transactions.validator.js';

describe('v2.6 Edit Transaksi Patungan (PATCH /api/v1/transactions/:id)', () => {
  it('validates UpdateTransactionSchema with optional amount, note null, occurredAt, and itemized splits', () => {
    const valid = UpdateTransactionSchema.safeParse({
      walletId: '11111111-1111-4111-8111-111111111111',
      totalAmountIdr: 41_000,
      note: null,
      occurredAt: '2026-12-11T05:00:00.000Z',
      splitMethod: 'equal',
      participantMemberIds: [
        '22222222-2222-4222-8222-222222222222',
        '33333333-3333-4333-8333-333333333333',
      ],
      items: [
        {
          name: 'Ayam Bakar',
          quantity: 1,
          unitPriceIdr: 21_000,
          subtotalIdr: 21_000,
          assignedMemberId: '33333333-3333-4333-8333-333333333333',
        },
        {
          name: 'Nasi & Es Teh',
          quantity: 1,
          unitPriceIdr: 20_000,
          subtotalIdr: 20_000,
          assignedMemberId: null,
        },
      ],
    });
    assert.equal(valid.success, true);

    const invalidZero = UpdateTransactionSchema.safeParse({
      totalAmountIdr: 0,
    });
    assert.equal(invalidZero.success, false);
  });

  it('allows editing when only payer own share is settled and rejects 409 Conflict when any debtor split is settled', () => {
    assert.doesNotThrow(() =>
      assertTransactionSplitsEditable([
        { creditorMemberId: 'm1', debtorMemberId: 'm1', paidAmountIdr: 52_500, status: 'settled' },
        { creditorMemberId: 'm1', debtorMemberId: 'm2', paidAmountIdr: 0, status: 'unpaid' },
      ])
    );

    assert.throws(
      () =>
        assertTransactionSplitsEditable([
          { creditorMemberId: 'm1', debtorMemberId: 'm1', paidAmountIdr: 52_500, status: 'settled' },
          { creditorMemberId: 'm1', debtorMemberId: 'm2', paidAmountIdr: 25_000, status: 'partial' },
        ]),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 409);
        assert.equal(err.code, 'TransactionHasSettlements');
        assert.equal(
          err.message,
          'Transaksi patungan sudah memiliki pelunasan dan tidak dapat diubah'
        );
        return true;
      }
    );
  });

  it('computes net integer wallet balance deltas for same-wallet and switched-wallet updates', () => {
    // Same wallet: old Rp56.000 -> new Rp41.000 => net delta +Rp15.000 returned to wallet
    const sameWallet = computeWalletBalanceUpdateDeltas({
      txType: 'group_split',
      oldWalletId: 'w1',
      newWalletId: 'w1',
      oldAmountIdr: 56_000,
      newAmountIdr: 41_000,
    });
    assert.equal(sameWallet.get('w1'), 15_000);
    assert.equal(sameWallet.size, 1);

    // Switched wallet: +56.000 back to w1, -41.000 deducted from w2
    const switchedWallet = computeWalletBalanceUpdateDeltas({
      txType: 'group_split',
      oldWalletId: 'w1',
      newWalletId: 'w2',
      oldAmountIdr: 56_000,
      newAmountIdr: 41_000,
    });
    assert.equal(switchedWallet.get('w1'), 56_000);
    assert.equal(switchedWallet.get('w2'), -41_000);

    // Identical wallet + identical amount produces 0 deltas
    const unchanged = computeWalletBalanceUpdateDeltas({
      txType: 'group_split',
      oldWalletId: 'w1',
      newWalletId: 'w1',
      oldAmountIdr: 41_000,
      newAmountIdr: 41_000,
    });
    assert.equal(unchanged.size, 0);
  });

  it('recalculates deterministic itemized splits preserving sum == new totalAmountIdr', () => {
    const result = computeItemizedSplits({
      totalAmountIdr: 41_000,
      payerMemberId: 'm1',
      participantMemberIds: ['m1', 'm2'],
      items: [
        { name: 'Kopi Khusus m2', quantity: 1, unitPriceIdr: 15_000, subtotalIdr: 15_000, assignedMemberId: 'm2' },
        { name: 'Snack Bersama', quantity: 1, unitPriceIdr: 26_000, subtotalIdr: 26_000, assignedMemberId: null },
      ],
    });
    // Shared pool = 41.000 - 15.000 = 26.000 -> 13.000 each -> m1 = 13.000, m2 = 28.000
    assert.equal(result.personalShareIdr, 13_000);
    const m2Share = result.splits.find((s) => s.memberId === 'm2')?.amountIdr;
    assert.equal(m2Share, 28_000);
    assert.equal(
      result.splits.reduce((acc, s) => acc + s.amountIdr, 0),
      41_000
    );
  });
});
