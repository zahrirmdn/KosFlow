import { z } from '@hono/zod-openapi';
import {
  MonthKeySchema,
  NonNegativeIdrSchema,
  SignedIdrSchema,
  UuidSchema,
} from './common.validator.js';

export const CategoryBucketSchema = z.enum([
  'income',
  'expense',
  'bill',
  'debt',
  'savings',
]);

export const BudgetStatusSchema = z.enum(['on_track', 'over_budget']);

export const BudgetsQuerySchema = z.object({
  month: MonthKeySchema.optional(),
});

export const BucketSummaryDtoSchema = z
  .object({
    bucket: CategoryBucketSchema,
    expectedIdr: NonNegativeIdrSchema,
    actualIdr: NonNegativeIdrSchema,
    remainingIdr: SignedIdrSchema,
    status: BudgetStatusSchema,
  })
  .openapi('BucketSummary');

export const CategoryBudgetBreakdownDtoSchema = z
  .object({
    categoryId: UuidSchema,
    categoryName: z.string(),
    bucket: CategoryBucketSchema,
    type: z.enum(['income', 'expense']),
    icon: z.string(),
    colorHex: z.string(),
    expectedIdr: NonNegativeIdrSchema,
    actualIdr: NonNegativeIdrSchema,
    remainingIdr: SignedIdrSchema,
    status: BudgetStatusSchema,
  })
  .openapi('CategoryBudgetBreakdown');

export const BudgetsSummaryResponseSchema = z
  .object({
    month: MonthKeySchema,
    rolloverBalanceIdr: SignedIdrSchema,
    totalExpectedExpenseIdr: NonNegativeIdrSchema,
    totalActualExpenseIdr: NonNegativeIdrSchema,
    totalRemainingExpenseIdr: SignedIdrSchema,
    personalBurdenLimitIdr: NonNegativeIdrSchema,
    personalBurdenActualIdr: NonNegativeIdrSchema,
    status: BudgetStatusSchema,
    buckets: z.array(BucketSummaryDtoSchema),
    categories: z.array(CategoryBudgetBreakdownDtoSchema),
  })
  .openapi('BudgetsSummaryResponse');

export const UpsertBudgetItemSchema = z.object({
  categoryId: UuidSchema,
  expectedAmountIdr: NonNegativeIdrSchema,
});

export const PutBudgetsRequestSchema = z
  .object({
    month: MonthKeySchema,
    items: z.array(UpsertBudgetItemSchema).min(1).max(50),
  })
  .openapi('PutBudgetsRequest');
