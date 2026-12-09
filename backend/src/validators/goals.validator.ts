import { z } from '@hono/zod-openapi';
import {
  MonthKeySchema,
  NonNegativeIdrSchema,
  PositiveIdrSchema,
  SignedIdrSchema,
  UuidSchema,
} from './common.validator.js';
import { TransactionDtoSchema } from './transactions.validator.js';

export const GoalStatusSchema = z.enum([
  'not_started',
  'in_progress',
  'completed',
  'paused',
]);

export const GoalsQuerySchema = z.object({
  month: MonthKeySchema.optional(),
});

export const GoalStepDtoSchema = z
  .object({
    id: UuidSchema,
    goalId: UuidSchema,
    title: z.string(),
    isCompleted: z.boolean(),
    sortOrder: z.number().int(),
    createdAt: z.string(),
  })
  .openapi('GoalStep');

export const GoalContributionDtoSchema = z
  .object({
    id: UuidSchema,
    goalId: UuidSchema,
    userId: UuidSchema,
    transactionId: UuidSchema.nullable(),
    walletId: UuidSchema.nullable(),
    walletName: z.string().nullable(),
    amountIdr: PositiveIdrSchema,
    note: z.string().nullable(),
    contributedAt: z.string(),
  })
  .openapi('GoalContribution');

export const FinancialGoalDtoSchema = z
  .object({
    id: UuidSchema,
    userId: UuidSchema,
    areaOfLife: z.string(),
    title: z.string(),
    targetAmountIdr: NonNegativeIdrSchema,
    currentAmountIdr: NonNegativeIdrSchema,
    reward: z.string().nullable(),
    status: GoalStatusSchema,
    deadlineDate: z.string().nullable(),
    walletId: UuidSchema.nullable(),
    walletName: z.string().nullable(),
    progressBps: z.number().int().min(0).max(10000),
    steps: z.array(GoalStepDtoSchema),
    contributions: z.array(GoalContributionDtoSchema),
    createdAt: z.string(),
    updatedAt: z.string(),
  })
  .openapi('FinancialGoal');

export const GoalsTrackerSummaryDtoSchema = z
  .object({
    monthlySavingTargetIdr: NonNegativeIdrSchema,
    monthlySavingActualIdr: NonNegativeIdrSchema,
    totalAccumulatedIdr: NonNegativeIdrSchema,
    activeGoalsCount: z.number().int().min(0),
    completedGoalsCount: z.number().int().min(0),
  })
  .openapi('GoalsTrackerSummary');

export const GoalsListResponseSchema = z
  .object({
    month: MonthKeySchema,
    summary: GoalsTrackerSummaryDtoSchema,
    goals: z.array(FinancialGoalDtoSchema),
  })
  .openapi('GoalsListResponse');

export const CreateGoalSchema = z
  .object({
    areaOfLife: z.string().trim().min(1).max(60).default('Keuangan'),
    title: z.string().trim().min(1).max(140),
    targetAmountIdr: NonNegativeIdrSchema.default(0),
    reward: z.string().trim().max(140).nullable().optional(),
    status: GoalStatusSchema.optional(),
    deadlineDate: z.string().datetime().nullable().optional(),
    walletId: UuidSchema.nullable().optional(),
    steps: z
      .array(
        z.object({
          title: z.string().trim().min(1).max(140),
          sortOrder: z.number().int().min(0).optional(),
        })
      )
      .max(30)
      .optional(),
  })
  .openapi('CreateGoalRequest');

export const UpdateGoalSchema = z
  .object({
    areaOfLife: z.string().trim().min(1).max(60).optional(),
    title: z.string().trim().min(1).max(140).optional(),
    targetAmountIdr: NonNegativeIdrSchema.optional(),
    reward: z.string().trim().max(140).nullable().optional(),
    status: GoalStatusSchema.optional(),
    deadlineDate: z.string().datetime().nullable().optional(),
    walletId: UuidSchema.nullable().optional(),
  })
  .openapi('UpdateGoalRequest');

export const CreateGoalStepSchema = z
  .object({
    title: z.string().trim().min(1).max(140),
    sortOrder: z.number().int().min(0).optional(),
  })
  .openapi('CreateGoalStepRequest');

export const UpdateGoalStepSchema = z
  .object({
    title: z.string().trim().min(1).max(140).optional(),
    isCompleted: z.boolean().optional(),
    sortOrder: z.number().int().min(0).optional(),
  })
  .openapi('UpdateGoalStepRequest');

export const ContributeGoalSchema = z
  .object({
    amountIdr: PositiveIdrSchema,
    walletId: UuidSchema.nullable().optional(),
    note: z.string().trim().max(500).nullable().optional(),
    idempotencyKey: z.string().trim().min(1).max(128).optional(),
  })
  .openapi('ContributeGoalRequest');

export const ContributeGoalResponseSchema = z
  .object({
    goal: FinancialGoalDtoSchema,
    contribution: GoalContributionDtoSchema,
    transaction: TransactionDtoSchema.nullable(),
    walletBalanceIdr: SignedIdrSchema.nullable(),
    idempotentReplay: z.boolean(),
  })
  .openapi('ContributeGoalResponse');
