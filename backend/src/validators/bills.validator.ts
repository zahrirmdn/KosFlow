import { z } from '@hono/zod-openapi';
import {
  MonthKeySchema,
  PositiveIdrSchema,
  SignedIdrSchema,
  UuidSchema,
} from './common.validator.js';
import { TransactionDtoSchema } from './transactions.validator.js';

export const RecurringBillTypeSchema = z.enum(['bill', 'debt']);
export const RecurringBillMonthStatusSchema = z.enum(['paid', 'unpaid', 'overdue']);

export const BillsQuerySchema = z.object({
  month: MonthKeySchema.optional(),
});

export const BillPaymentSummarySchema = z
  .object({
    id: UuidSchema,
    monthKey: MonthKeySchema,
    transactionId: UuidSchema,
    paidAmountIdr: PositiveIdrSchema,
    paidAt: z.string(),
  })
  .openapi('BillPaymentSummary');

export const RecurringBillDtoSchema = z
  .object({
    id: UuidSchema,
    userId: UuidSchema,
    categoryId: UuidSchema,
    categoryName: z.string(),
    walletId: UuidSchema.nullable(),
    walletName: z.string().nullable(),
    title: z.string(),
    billType: RecurringBillTypeSchema,
    amountIdr: PositiveIdrSchema,
    dueDay: z.number().int().min(1).max(31),
    isActive: z.boolean(),
    monthStatus: RecurringBillMonthStatusSchema,
    payment: BillPaymentSummarySchema.nullable(),
    createdAt: z.string(),
    updatedAt: z.string(),
  })
  .openapi('RecurringBill');

export const CreateBillSchema = z
  .object({
    title: z.string().trim().min(1).max(120),
    categoryId: UuidSchema,
    walletId: UuidSchema.nullable().optional(),
    billType: RecurringBillTypeSchema,
    amountIdr: PositiveIdrSchema,
    dueDay: z.number().int().min(1).max(31),
  })
  .openapi('CreateBillRequest');

export const UpdateBillSchema = z
  .object({
    title: z.string().trim().min(1).max(120).optional(),
    categoryId: UuidSchema.optional(),
    walletId: UuidSchema.nullable().optional(),
    billType: RecurringBillTypeSchema.optional(),
    amountIdr: PositiveIdrSchema.optional(),
    dueDay: z.number().int().min(1).max(31).optional(),
    isActive: z.boolean().optional(),
  })
  .openapi('UpdateBillRequest');

export const PayBillSchema = z
  .object({
    monthKey: MonthKeySchema.optional(),
    walletId: UuidSchema.optional(),
    amountIdr: PositiveIdrSchema.optional(),
    note: z.string().trim().max(500).optional(),
  })
  .openapi('PayBillRequest');

export const PayBillResponseSchema = z
  .object({
    payment: BillPaymentSummarySchema,
    transaction: TransactionDtoSchema,
    walletBalanceIdr: SignedIdrSchema,
  })
  .openapi('PayBillResponse');
