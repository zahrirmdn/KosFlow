import { and, asc, desc, eq, gte, inArray, isNull, lt, or, sql } from 'drizzle-orm';
import { db, type DbTransaction } from '../db/index.js';
import {
  categories,
  categoryBudgets,
  financialGoals,
  goalContributions,
  goalSteps,
  transactions,
  wallets,
} from '../db/schema.js';
import { getBillingCycleRange } from '../lib/date-cycle.js';
import { getUserPaydayDay } from './account.service.js';
import { AppError } from './errors.js';

export type GoalStatus = 'not_started' | 'in_progress' | 'completed' | 'paused';

// ============================================================================
// Pure Integer-Safe Goal Calculations
// ============================================================================

export function resolveNextGoalStatus(input: {
  currentStatus: GoalStatus;
  targetAmountIdr: number;
  nextCurrentAmountIdr: number;
}): GoalStatus {
  if (input.targetAmountIdr > 0 && input.nextCurrentAmountIdr >= input.targetAmountIdr) {
    return 'completed';
  }
  if (input.currentStatus === 'not_started' && input.nextCurrentAmountIdr > 0) {
    return 'in_progress';
  }
  return input.currentStatus;
}

export function computeGoalProgressBps(input: {
  status: GoalStatus;
  targetAmountIdr: number;
  currentAmountIdr: number;
  steps: Array<{ isCompleted: boolean }>;
}): number {
  if (input.targetAmountIdr > 0) {
    if (input.currentAmountIdr <= 0) return 0;
    return Math.min(
      10_000,
      Math.floor((input.currentAmountIdr * 10_000) / input.targetAmountIdr)
    );
  }
  if (input.steps.length > 0) {
    const completed = input.steps.filter((s) => s.isCompleted).length;
    return Math.floor((completed * 10_000) / input.steps.length);
  }
  return input.status === 'completed' ? 10_000 : 0;
}

export function computeGoalsTrackerSummary(input: {
  goals: Array<{ currentAmountIdr: number; status: GoalStatus }>;
  monthlySavingTargetIdr: number;
  monthlySavingActualIdr: number;
}) {
  let totalAccumulatedIdr = 0;
  let activeGoalsCount = 0;
  let completedGoalsCount = 0;

  for (const goal of input.goals) {
    totalAccumulatedIdr += goal.currentAmountIdr;
    if (goal.status === 'completed') {
      completedGoalsCount += 1;
    } else if (goal.status === 'not_started' || goal.status === 'in_progress') {
      activeGoalsCount += 1;
    }
  }

  return {
    monthlySavingTargetIdr: input.monthlySavingTargetIdr,
    monthlySavingActualIdr: input.monthlySavingActualIdr,
    totalAccumulatedIdr,
    activeGoalsCount,
    completedGoalsCount,
  };
}

// ============================================================================
// Serializers & Queries
// ============================================================================

function serializeStep(row: typeof goalSteps.$inferSelect) {
  return {
    id: row.id,
    goalId: row.goalId,
    title: row.title,
    isCompleted: row.isCompleted,
    sortOrder: row.sortOrder,
    createdAt: row.createdAt.toISOString(),
  };
}

function serializeContribution(
  row: typeof goalContributions.$inferSelect,
  walletNameById: Map<string, string>
) {
  return {
    id: row.id,
    goalId: row.goalId,
    userId: row.userId,
    transactionId: row.transactionId,
    walletId: row.walletId,
    walletName: row.walletId ? (walletNameById.get(row.walletId) ?? null) : null,
    amountIdr: row.amountIdr,
    note: row.note,
    contributedAt: row.contributedAt.toISOString(),
  };
}

function serializeGoal(
  row: typeof financialGoals.$inferSelect,
  steps: Array<typeof goalSteps.$inferSelect>,
  contributions: Array<typeof goalContributions.$inferSelect>,
  walletNameById: Map<string, string>
) {
  return {
    id: row.id,
    userId: row.userId,
    areaOfLife: row.areaOfLife,
    title: row.title,
    targetAmountIdr: row.targetAmountIdr,
    currentAmountIdr: row.currentAmountIdr,
    reward: row.reward,
    status: row.status,
    deadlineDate: row.deadlineDate ? row.deadlineDate.toISOString() : null,
    walletId: row.walletId,
    walletName: row.walletId ? (walletNameById.get(row.walletId) ?? null) : null,
    progressBps: computeGoalProgressBps({
      status: row.status,
      targetAmountIdr: row.targetAmountIdr,
      currentAmountIdr: row.currentAmountIdr,
      steps,
    }),
    steps: steps.map(serializeStep),
    contributions: contributions.slice(0, 10).map((c) => serializeContribution(c, walletNameById)),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export async function getGoalsTrackerOverview(userId: string, monthParam?: string) {
  const paydayDay = await getUserPaydayDay(userId);
  const { periodMonth, start, end } = getBillingCycleRange(monthParam, paydayDay);

  const [goalRows, userWallets, savingCategories, monthlySavingContribAgg] = await Promise.all([
    db
      .select()
      .from(financialGoals)
      .where(eq(financialGoals.userId, userId))
      .orderBy(desc(financialGoals.updatedAt), asc(financialGoals.createdAt)),
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.userId, userId)),
    db
      .select({ id: categories.id })
      .from(categories)
      .where(
        and(
          eq(categories.bucket, 'savings'),
          or(isNull(categories.userId), eq(categories.userId, userId))
        )
      ),
    db
      .select({
        totalContributed: sql<number>`COALESCE(SUM(${goalContributions.amountIdr}), 0)::bigint`,
      })
      .from(goalContributions)
      .where(
        and(
          eq(goalContributions.userId, userId),
          gte(goalContributions.contributedAt, start),
          lt(goalContributions.contributedAt, end)
        )
      ),
  ]);

  const savingCatIds = savingCategories.map((c) => c.id);
  let monthlySavingTargetIdr = 0;
  if (savingCatIds.length > 0) {
    const [budgetAgg] = await db
      .select({
        totalTarget: sql<number>`COALESCE(SUM(${categoryBudgets.expectedAmountIdr}), 0)::bigint`,
      })
      .from(categoryBudgets)
      .where(
        and(
          eq(categoryBudgets.userId, userId),
          eq(categoryBudgets.monthKey, periodMonth),
          inArray(categoryBudgets.categoryId, savingCatIds)
        )
      );
    monthlySavingTargetIdr = Number(budgetAgg?.totalTarget ?? 0);
  }

  const goalIds = goalRows.map((g) => g.id);
  const [stepRows, contributionRows] =
    goalIds.length > 0
      ? await Promise.all([
          db
            .select()
            .from(goalSteps)
            .where(inArray(goalSteps.goalId, goalIds))
            .orderBy(asc(goalSteps.sortOrder), asc(goalSteps.createdAt)),
          db
            .select()
            .from(goalContributions)
            .where(inArray(goalContributions.goalId, goalIds))
            .orderBy(desc(goalContributions.contributedAt)),
        ])
      : [[], []];

  const stepsByGoalId = new Map<string, Array<typeof goalSteps.$inferSelect>>();
  for (const step of stepRows) {
    const list = stepsByGoalId.get(step.goalId) ?? [];
    list.push(step);
    stepsByGoalId.set(step.goalId, list);
  }

  const contribsByGoalId = new Map<string, Array<typeof goalContributions.$inferSelect>>();
  for (const contrib of contributionRows) {
    const list = contribsByGoalId.get(contrib.goalId) ?? [];
    list.push(contrib);
    contribsByGoalId.set(contrib.goalId, list);
  }

  const walletNameById = new Map(userWallets.map((w) => [w.id, w.name]));

  const serializedGoals = goalRows.map((goal) =>
    serializeGoal(
      goal,
      stepsByGoalId.get(goal.id) ?? [],
      contribsByGoalId.get(goal.id) ?? [],
      walletNameById
    )
  );

  return {
    month: periodMonth,
    summary: computeGoalsTrackerSummary({
      goals: goalRows,
      monthlySavingTargetIdr,
      monthlySavingActualIdr: Number(monthlySavingContribAgg[0]?.totalContributed ?? 0),
    }),
    goals: serializedGoals,
  };
}

export async function getSingleGoalDto(userId: string, goalId: string) {
  const [goal] = await db
    .select()
    .from(financialGoals)
    .where(and(eq(financialGoals.id, goalId), eq(financialGoals.userId, userId)))
    .limit(1);

  if (!goal) {
    throw new AppError(404, 'GoalNotFound', 'Target tabungan tidak ditemukan.');
  }

  const [steps, contributions, userWallets] = await Promise.all([
    db
      .select()
      .from(goalSteps)
      .where(eq(goalSteps.goalId, goal.id))
      .orderBy(asc(goalSteps.sortOrder), asc(goalSteps.createdAt)),
    db
      .select()
      .from(goalContributions)
      .where(eq(goalContributions.goalId, goal.id))
      .orderBy(desc(goalContributions.contributedAt))
      .limit(20),
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.userId, userId)),
  ]);

  const walletNameById = new Map(userWallets.map((w) => [w.id, w.name]));
  return serializeGoal(goal, steps, contributions, walletNameById);
}

// ============================================================================
// ACID Goal Contribution
// ============================================================================

export async function contributeToGoal(input: {
  userId: string;
  goalId: string;
  amountIdr: number;
  walletId?: string | null;
  note?: string | null;
  idempotencyKey?: string | null;
}) {
  if (!Number.isSafeInteger(input.amountIdr) || input.amountIdr <= 0) {
    throw new AppError(400, 'InvalidAmount', 'Nominal setoran wajib bilangan bulat positif.');
  }

  const txResult = await db.transaction(async (tx: DbTransaction) => {
    if (input.idempotencyKey) {
      const [existingContrib] = await tx
        .select()
        .from(goalContributions)
        .where(
          and(
            eq(goalContributions.userId, input.userId),
            eq(goalContributions.idempotencyKey, input.idempotencyKey)
          )
        )
        .limit(1);

      if (existingContrib) {
        let existingTx: typeof transactions.$inferSelect | null = null;
        if (existingContrib.transactionId) {
          const [t] = await tx
            .select()
            .from(transactions)
            .where(eq(transactions.id, existingContrib.transactionId))
            .limit(1);
          existingTx = t ?? null;
        }

        let walletBalanceIdr: number | null = null;
        if (existingContrib.walletId) {
          const [w] = await tx
            .select({ balanceIdr: wallets.balanceIdr })
            .from(wallets)
            .where(eq(wallets.id, existingContrib.walletId))
            .limit(1);
          walletBalanceIdr = w?.balanceIdr ?? null;
        }

        return {
          contribution: existingContrib,
          transaction: existingTx,
          walletBalanceIdr,
          idempotentReplay: true,
        };
      }
    }

    const [lockedGoal] = await tx
      .select()
      .from(financialGoals)
      .where(
        and(eq(financialGoals.id, input.goalId), eq(financialGoals.userId, input.userId))
      )
      .for('update');

    if (!lockedGoal) {
      throw new AppError(404, 'GoalNotFound', 'Target tabungan tidak ditemukan.');
    }

    const now = new Date();
    let createdTx: typeof transactions.$inferSelect | null = null;
    let walletBalanceIdr: number | null = null;

    if (input.walletId) {
      const [lockedWallet] = await tx
        .select()
        .from(wallets)
        .where(
          and(
            eq(wallets.id, input.walletId),
            eq(wallets.userId, input.userId),
            eq(wallets.isArchived, false)
          )
        )
        .for('update');

      if (!lockedWallet) {
        throw new AppError(404, 'WalletNotFound', 'Dompet sumber tidak ditemukan.');
      }

      const [savingCategory] = await tx
        .select({ id: categories.id })
        .from(categories)
        .where(
          and(
            eq(categories.bucket, 'savings'),
            or(isNull(categories.userId), eq(categories.userId, input.userId))
          )
        )
        .orderBy(asc(categories.createdAt))
        .limit(1);

      const [updatedWallet] = await tx
        .update(wallets)
        .set({
          balanceIdr: sql`${wallets.balanceIdr} - ${input.amountIdr}`,
          updatedAt: now,
        })
        .where(eq(wallets.id, lockedWallet.id))
        .returning({ balanceIdr: wallets.balanceIdr });

      walletBalanceIdr = updatedWallet!.balanceIdr;

      const [txRow] = await tx
        .insert(transactions)
        .values({
          userId: input.userId,
          walletId: lockedWallet.id,
          toWalletId: null,
          categoryId: savingCategory?.id ?? null,
          groupId: null,
          type: 'expense',
          totalAmountIdr: input.amountIdr,
          personalShareIdr: input.amountIdr,
          note: input.note?.trim() || `Setor Target: ${lockedGoal.title}`,
          source: 'app',
          idempotencyKey: null,
          occurredAt: now,
        })
        .returning();

      createdTx = txRow!;
    }

    const nextCurrentAmountIdr = lockedGoal.currentAmountIdr + input.amountIdr;
    const nextStatus = resolveNextGoalStatus({
      currentStatus: lockedGoal.status,
      targetAmountIdr: lockedGoal.targetAmountIdr,
      nextCurrentAmountIdr,
    });

    await tx
      .update(financialGoals)
      .set({
        currentAmountIdr: nextCurrentAmountIdr,
        status: nextStatus,
        updatedAt: now,
      })
      .where(eq(financialGoals.id, lockedGoal.id));

    const [createdContribution] = await tx
      .insert(goalContributions)
      .values({
        goalId: lockedGoal.id,
        userId: input.userId,
        transactionId: createdTx?.id ?? null,
        walletId: input.walletId ?? null,
        amountIdr: input.amountIdr,
        note: input.note?.trim() || null,
        idempotencyKey: input.idempotencyKey ?? null,
        contributedAt: now,
      })
      .returning();

    return {
      contribution: createdContribution!,
      transaction: createdTx,
      walletBalanceIdr,
      idempotentReplay: false,
    };
  });

  const [goalDto, userWallets] = await Promise.all([
    getSingleGoalDto(input.userId, input.goalId),
    db
      .select({ id: wallets.id, name: wallets.name })
      .from(wallets)
      .where(eq(wallets.userId, input.userId)),
  ]);

  const walletNameById = new Map(userWallets.map((w) => [w.id, w.name]));

  return {
    goal: goalDto,
    contribution: serializeContribution(txResult.contribution, walletNameById),
    transaction: txResult.transaction
      ? {
          id: txResult.transaction.id,
          userId: txResult.transaction.userId,
          walletId: txResult.transaction.walletId,
          toWalletId: txResult.transaction.toWalletId,
          categoryId: txResult.transaction.categoryId,
          groupId: txResult.transaction.groupId,
          type: txResult.transaction.type,
          totalAmountIdr: txResult.transaction.totalAmountIdr,
          personalShareIdr: txResult.transaction.personalShareIdr,
          note: txResult.transaction.note,
          source: txResult.transaction.source,
          idempotencyKey: txResult.transaction.idempotencyKey,
          occurredAt: txResult.transaction.occurredAt.toISOString(),
          createdAt: txResult.transaction.createdAt.toISOString(),
        }
      : null,
    walletBalanceIdr: txResult.walletBalanceIdr,
    idempotentReplay: txResult.idempotentReplay,
  };
}
