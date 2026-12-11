import { z } from '@hono/zod-openapi';
import {
  NonNegativeIdrSchema,
  PositiveIdrSchema,
  SignedIdrSchema,
  UuidSchema,
} from './common.validator.js';

export const TransactionTypeSchema = z.enum(['income', 'expense', 'transfer', 'group_split']);
export const TransactionSourceSchema = z.enum(['app', 'shortcut']);
export const SplitMethodSchema = z.enum(['equal', 'exact']);

export const ExactAllocationSchema = z.object({
  memberId: UuidSchema,
  amountIdr: PositiveIdrSchema,
});

export const TransactionItemInputSchema = z.object({
  name: z.string().trim().min(1).max(200),
  quantity: z.number().int().min(1).max(9999).default(1),
  unitPriceIdr: NonNegativeIdrSchema,
  subtotalIdr: PositiveIdrSchema,
  assignedMemberId: UuidSchema.nullable().optional(),
});

export const CreateTransactionSchema = z
  .object({
    type: TransactionTypeSchema,
    walletId: UuidSchema.optional(),
    useDefaultWallet: z.boolean().default(false),
    toWalletId: UuidSchema.optional(),
    categoryId: UuidSchema.optional(),
    groupId: UuidSchema.optional(),
    totalAmountIdr: PositiveIdrSchema,
    note: z.string().trim().max(500).optional(),
    receiptUrl: z.string().url().max(1000).nullable().optional(),
    source: TransactionSourceSchema.default('app'),
    idempotencyKey: z.string().trim().min(1).max(128).optional(),
    occurredAt: z.string().datetime().optional(),
    splitMethod: SplitMethodSchema.optional(),
    participantMemberIds: z.array(UuidSchema).min(1).optional(),
    exactAllocations: z.array(ExactAllocationSchema).min(1).optional(),
    items: z.array(TransactionItemInputSchema).max(100).optional(),
  })
  .superRefine((data, ctx) => {
    if (!data.walletId && !data.useDefaultWallet) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ['walletId'],
        message: 'walletId wajib diisi kecuali useDefaultWallet bernilai true.',
      });
    }

    if (data.type === 'transfer') {
      if (!data.toWalletId) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['toWalletId'],
          message: 'toWalletId wajib diisi untuk transaksi transfer.',
        });
      }
      if (data.walletId && data.toWalletId && data.walletId === data.toWalletId) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['toWalletId'],
          message: 'Dompet tujuan tidak boleh sama dengan dompet asal.',
        });
      }
    }

    if (data.type === 'group_split') {
      if (!data.groupId) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['groupId'],
          message: 'groupId wajib diisi untuk transaksi group_split.',
        });
      }
      if (!data.splitMethod) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['splitMethod'],
          message: 'splitMethod (equal/exact) wajib diisi untuk group_split.',
        });
      } else if (data.splitMethod === 'equal' && !data.participantMemberIds?.length) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['participantMemberIds'],
          message: 'participantMemberIds wajib diisi untuk splitMethod equal.',
        });
      } else if (data.splitMethod === 'exact' && !data.exactAllocations?.length) {
        ctx.addIssue({
          code: z.ZodIssueCode.custom,
          path: ['exactAllocations'],
          message: 'exactAllocations wajib diisi untuk splitMethod exact.',
        });
      }
    }
  })
  .openapi('CreateTransactionRequest');

export const ListTransactionsQuerySchema = z.object({
  type: TransactionTypeSchema.optional(),
  walletId: UuidSchema.optional(),
  groupId: UuidSchema.optional(),
  limit: z.coerce.number().int().min(1).max(100).default(30),
  offset: z.coerce.number().int().min(0).default(0),
});

export const TransactionDtoSchema = z
  .object({
    id: UuidSchema,
    userId: UuidSchema,
    walletId: UuidSchema,
    toWalletId: UuidSchema.nullable(),
    categoryId: UuidSchema.nullable(),
    groupId: UuidSchema.nullable(),
    type: TransactionTypeSchema,
    totalAmountIdr: PositiveIdrSchema,
    personalShareIdr: NonNegativeIdrSchema,
    note: z.string().nullable(),
    receiptUrl: z.string().nullable().optional(),
    source: TransactionSourceSchema,
    idempotencyKey: z.string().nullable(),
    occurredAt: z.string(),
    createdAt: z.string(),
  })
  .openapi('Transaction');

export const ExpenseSplitDtoSchema = z
  .object({
    id: UuidSchema,
    transactionId: UuidSchema,
    groupId: UuidSchema,
    creditorMemberId: UuidSchema,
    debtorMemberId: UuidSchema,
    owedAmountIdr: PositiveIdrSchema,
    paidAmountIdr: NonNegativeIdrSchema,
    status: z.enum(['unpaid', 'partial', 'settled']),
  })
  .openapi('ExpenseSplit');

export const DashboardSummaryQuerySchema = z.object({
  month: z
    .string()
    .regex(/^\d{4}-\d{2}$/, 'Format bulan harus YYYY-MM')
    .optional(),
});

export const DashboardSummaryResponseSchema = z
  .object({
    periodMonth: z.string(),
    totalWalletBalanceIdr: SignedIdrSchema,
    monthlyIncomeIdr: NonNegativeIdrSchema,
    monthlyExpenseIdr: NonNegativeIdrSchema,
    monthlyBudgetLimitIdr: NonNegativeIdrSchema,
    monthlyPersonalBurdenActualIdr: NonNegativeIdrSchema,
    netCashflowIdr: SignedIdrSchema,
    totalReceivableIdr: NonNegativeIdrSchema,
    totalPayableIdr: NonNegativeIdrSchema,
  })
  .openapi('DashboardSummaryResponse');

export const TransactionIdParamSchema = z.object({
  id: UuidSchema,
});

export const TransactionItemDtoSchema = z
  .object({
    id: UuidSchema,
    name: z.string(),
    quantity: z.number().int(),
    unitPriceIdr: NonNegativeIdrSchema,
    subtotalIdr: PositiveIdrSchema,
    assignedMemberId: UuidSchema.nullable(),
    assignedMemberName: z.string().nullable(),
    sortOrder: z.number().int(),
  })
  .openapi('TransactionItem');

export const TransactionSplitDetailDtoSchema = z
  .object({
    id: UuidSchema,
    creditorMemberId: UuidSchema,
    creditorName: z.string(),
    debtorMemberId: UuidSchema,
    debtorName: z.string(),
    owedAmountIdr: PositiveIdrSchema,
    paidAmountIdr: NonNegativeIdrSchema,
    status: z.enum(['unpaid', 'partial', 'settled']),
  })
  .openapi('TransactionSplitDetail');

export const PaymentAccountDetailsSchema = z
  .object({
    rawText: z.string().nullable(),
    bankName: z.string().nullable(),
    accountNumber: z.string().nullable(),
    accountHolder: z.string().nullable(),
  })
  .openapi('PaymentAccountDetails');

export const TransactionDetailResponseSchema = z
  .object({
    transaction: TransactionDtoSchema,
    group: z.object({ id: UuidSchema, name: z.string() }).nullable(),
    wallet: z.object({ id: UuidSchema, name: z.string() }).nullable(),
    category: z.object({ id: UuidSchema, name: z.string() }).nullable(),
    payer: z.object({
      memberId: UuidSchema.nullable(),
      displayName: z.string(),
    }),
    payerPaymentAccount: PaymentAccountDetailsSchema,
    items: z.array(TransactionItemDtoSchema),
    splits: z.array(TransactionSplitDetailDtoSchema),
    viewerMemberId: UuidSchema.nullable(),
    canDelete: z.boolean().optional(),
    canEdit: z.boolean().optional(),
  })
  .openapi('TransactionDetailResponse');

export const UpdateTransactionSchema = z
  .object({
    walletId: UuidSchema.optional(),
    toWalletId: UuidSchema.nullable().optional(),
    categoryId: UuidSchema.nullable().optional(),
    totalAmountIdr: PositiveIdrSchema.optional(),
    note: z.string().trim().max(500).nullable().optional(),
    receiptUrl: z.string().url().max(1000).nullable().optional(),
    occurredAt: z.string().datetime().optional(),
    splitMethod: SplitMethodSchema.optional(),
    participantMemberIds: z.array(UuidSchema).min(1).optional(),
    exactAllocations: z.array(ExactAllocationSchema).min(1).optional(),
    items: z.array(TransactionItemInputSchema).max(100).nullable().optional(),
  })
  .openapi('UpdateTransactionRequest');

export const UpdateTransactionResponseSchema = z
  .object({
    transaction: TransactionDtoSchema,
    splits: z.array(ExpenseSplitDtoSchema),
    walletBalanceIdr: SignedIdrSchema,
  })
  .openapi('UpdateTransactionResponse');

export const DeleteTransactionResponseSchema = z
  .object({
    deletedTransactionId: UuidSchema,
    reversedWalletId: UuidSchema,
    walletBalanceIdr: SignedIdrSchema,
    reversedToWalletId: UuidSchema.nullable(),
    toWalletBalanceIdr: SignedIdrSchema.nullable(),
    reopenedBillMonthKey: z.string().nullable(),
    adjustedGoalId: UuidSchema.nullable(),
    message: z.string(),
  })
  .openapi('DeleteTransactionResponse');
