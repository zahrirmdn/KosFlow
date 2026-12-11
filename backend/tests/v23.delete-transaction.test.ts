import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  assertTransactionSplitsDeletable,
  calculateGroupBalancesAndDebts,
  computeGoalStateAfterContributionReversal,
  computeWalletBalanceReversal,
} from '../src/services/expense.service.js';

describe('v2.3 Hapus Catatan Transaksi (ACID Reversal Rules)', () => {
  it('computes exact integer wallet balance reversal for expense, income, transfer, and group_split', () => {
    // Expense Rp25.000 -> kembalikan +25.000 ke dompet asal
    assert.deepEqual(computeWalletBalanceReversal('expense', 25_000), {
      sourceDeltaIdr: 25_000,
      targetDeltaIdr: 0,
    });

    // Income Rp1.500.000 -> kurangi -1.500.000 dari dompet asal
    assert.deepEqual(computeWalletBalanceReversal('income', 1_500_000), {
      sourceDeltaIdr: -1_500_000,
      targetDeltaIdr: 0,
    });

    // Transfer Rp300.000 -> +300.000 ke dompet asal, -300.000 dari dompet tujuan
    assert.deepEqual(computeWalletBalanceReversal('transfer', 300_000), {
      sourceDeltaIdr: 300_000,
      targetDeltaIdr: -300_000,
    });

    // Group split Rp120.000 -> kembalikan penuh +120.000 ke dompet pentalang
    assert.deepEqual(computeWalletBalanceReversal('group_split', 120_000), {
      sourceDeltaIdr: 120_000,
      targetDeltaIdr: 0,
    });
  });

  it('allows deleting unpaid split transactions (ignoring payer own share) and clears member debt back to zero', () => {
    assert.doesNotThrow(() =>
      assertTransactionSplitsDeletable([
        { creditorMemberId: 'm1', debtorMemberId: 'm1', paidAmountIdr: 52_500, status: 'settled' },
        { creditorMemberId: 'm1', debtorMemberId: 'm2', paidAmountIdr: 0, status: 'unpaid' },
      ])
    );

    const beforeDelete = calculateGroupBalancesAndDebts(
      'g1',
      [
        { id: 'm1', userId: 'u1', displayName: 'Zahri', isGuest: false, isActive: true },
        { id: 'm2', userId: 'u2', displayName: 'Budi', isGuest: false, isActive: true },
      ],
      [{ creditorMemberId: 'm1', debtorMemberId: 'm2', owedAmountIdr: 50_000 }],
      []
    );
    assert.equal(beforeDelete.simplifiedDebts.length, 1);

    // After deleting unpaid splits
    const afterDelete = calculateGroupBalancesAndDebts(
      'g1',
      [
        { id: 'm1', userId: 'u1', displayName: 'Zahri', isGuest: false, isActive: true },
        { id: 'm2', userId: 'u2', displayName: 'Budi', isGuest: false, isActive: true },
      ],
      [],
      []
    );
    assert.equal(afterDelete.simplifiedDebts.length, 0);
    assert.equal(afterDelete.memberBalances[0]!.netBalanceIdr, 0);
    assert.equal(afterDelete.memberBalances[1]!.netBalanceIdr, 0);
  });

  it('rejects deleting group_split with 409 Conflict when any split has partial/settled payment', () => {
    for (const settledSplit of [
      { paidAmountIdr: 10_000, status: 'partial' as const },
      { paidAmountIdr: 50_000, status: 'settled' as const },
      { paidAmountIdr: 0, status: 'settled' as const },
    ]) {
      assert.throws(
        () =>
          assertTransactionSplitsDeletable([
            { paidAmountIdr: 0, status: 'unpaid' },
            settledSplit,
          ]),
        (err: unknown) => {
          assert.ok(err instanceof AppError);
          assert.equal(err.statusCode, 409);
          assert.equal(err.code, 'TransactionHasSettlements');
          assert.equal(
            err.message,
            'Transaksi patungan sudah memiliki pelunasan dan tidak dapat dihapus'
          );
          return true;
        }
      );
    }
  });

  it('reverses goal contribution and reverts completed status when balance drops below target', () => {
    const revertedToInProgress = computeGoalStateAfterContributionReversal(
      { currentAmountIdr: 1_000_000, targetAmountIdr: 1_000_000, status: 'completed' },
      250_000
    );
    assert.deepEqual(revertedToInProgress, {
      currentAmountIdr: 750_000,
      status: 'in_progress',
    });

    const revertedToNotStarted = computeGoalStateAfterContributionReversal(
      { currentAmountIdr: 500_000, targetAmountIdr: 500_000, status: 'completed' },
      600_000
    );
    assert.deepEqual(revertedToNotStarted, {
      currentAmountIdr: 0,
      status: 'not_started',
    });
  });
});
