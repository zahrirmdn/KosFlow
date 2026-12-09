import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { AppError } from '../src/services/errors.js';
import {
  computeGoalProgressBps,
  computeGoalsTrackerSummary,
  contributeToGoal,
  resolveNextGoalStatus,
} from '../src/services/goals.service.js';

describe('computeGoalProgressBps', () => {
  it('menghitung progres finansial berbasis integer basis points dan cap di 10000 (100%)', () => {
    assert.equal(
      computeGoalProgressBps({
        status: 'in_progress',
        targetAmountIdr: 2_000_000,
        currentAmountIdr: 500_000,
        steps: [],
      }),
      2_500 // 25.00%
    );

    assert.equal(
      computeGoalProgressBps({
        status: 'completed',
        targetAmountIdr: 1_000_000,
        currentAmountIdr: 1_300_000,
        steps: [],
      }),
      10_000 // Capped at 100%
    );
  });

  it('menghitung progres target non-finansial (targetAmountIdr == 0) berdasarkan persentase steps selesai', () => {
    assert.equal(
      computeGoalProgressBps({
        status: 'in_progress',
        targetAmountIdr: 0,
        currentAmountIdr: 0,
        steps: [{ isCompleted: true }, { isCompleted: false }, { isCompleted: true }, { isCompleted: false }],
      }),
      5_000 // 2/4 = 50%
    );

    assert.equal(
      computeGoalProgressBps({
        status: 'completed',
        targetAmountIdr: 0,
        currentAmountIdr: 0,
        steps: [],
      }),
      10_000
    );
  });
});

describe('resolveNextGoalStatus (Auto-Complete & Status Transition)', () => {
  it('berubah otomatis dari not_started ke in_progress saat setoran pertama belum mencapai target', () => {
    const next = resolveNextGoalStatus({
      currentStatus: 'not_started',
      targetAmountIdr: 3_000_000,
      nextCurrentAmountIdr: 500_000,
    });
    assert.equal(next, 'in_progress');
  });

  it('auto-complete ke completed saat currentAmountIdr >= targetAmountIdr', () => {
    assert.equal(
      resolveNextGoalStatus({
        currentStatus: 'in_progress',
        targetAmountIdr: 1_500_000,
        nextCurrentAmountIdr: 1_500_000,
      }),
      'completed'
    );
    assert.equal(
      resolveNextGoalStatus({
        currentStatus: 'not_started',
        targetAmountIdr: 1_000_000,
        nextCurrentAmountIdr: 1_250_000,
      }),
      'completed'
    );
  });

  it('tidak mengubah paused menjadi completed jika targetAmountIdr == 0', () => {
    assert.equal(
      resolveNextGoalStatus({
        currentStatus: 'paused',
        targetAmountIdr: 0,
        nextCurrentAmountIdr: 200_000,
      }),
      'paused'
    );
  });
});

describe('computeGoalsTrackerSummary', () => {
  it('mengakumulasi total tabungan dan jumlah goal aktif vs selesai dengan presisi integer', () => {
    const summary = computeGoalsTrackerSummary({
      goals: [
        { currentAmountIdr: 1_200_000, status: 'in_progress' },
        { currentAmountIdr: 3_000_000, status: 'completed' },
        { currentAmountIdr: 0, status: 'not_started' },
        { currentAmountIdr: 250_000, status: 'paused' },
      ],
      monthlySavingTargetIdr: 1_000_000,
      monthlySavingActualIdr: 650_000,
    });

    assert.equal(summary.totalAccumulatedIdr, 4_450_000);
    assert.equal(summary.activeGoalsCount, 2);
    assert.equal(summary.completedGoalsCount, 1);
    assert.equal(summary.monthlySavingTargetIdr, 1_000_000);
    assert.equal(summary.monthlySavingActualIdr, 650_000);
  });

  it('menolak nominal setoran <= 0 atau non-integer dengan AppError 400 InvalidAmount', async () => {
    await assert.rejects(
      () =>
        contributeToGoal({
          userId: 'user-1',
          goalId: 'goal-1',
          amountIdr: 0,
        }),
      (err: unknown) => {
        assert(err instanceof AppError);
        assert.equal(err.statusCode, 400);
        assert.equal(err.code, 'InvalidAmount');
        return true;
      }
    );

    await assert.rejects(
      () =>
        contributeToGoal({
          userId: 'user-1',
          goalId: 'goal-1',
          amountIdr: 100.5,
        }),
      (err: unknown) => err instanceof AppError && err.code === 'InvalidAmount'
    );
  });
});
