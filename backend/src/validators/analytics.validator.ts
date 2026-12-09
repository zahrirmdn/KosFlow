import { z } from '@hono/zod-openapi';
import {
  MonthKeySchema,
  NonNegativeIdrSchema,
  UuidSchema,
} from './common.validator.js';
import { CategoryBucketSchema } from './budgets.validator.js';

export const AnalyticsMonthlyQuerySchema = z.object({
  month: MonthKeySchema.optional(),
});

export const TopSpendingCategoryDtoSchema = z
  .object({
    categoryId: UuidSchema.nullable(),
    categoryName: z.string(),
    bucket: CategoryBucketSchema,
    icon: z.string(),
    colorHex: z.string(),
    totalIdr: NonNegativeIdrSchema,
    percentageBps: z.number().int().min(0).max(10000),
  })
  .openapi('TopSpendingCategory');

export const MonthlyAnalyticsResponseSchema = z
  .object({
    month: MonthKeySchema,
    totalSpendingIdr: NonNegativeIdrSchema,
    categories: z.array(TopSpendingCategoryDtoSchema),
  })
  .openapi('MonthlyAnalyticsResponse');
