import { z } from '@hono/zod-openapi';
import { NonNegativeIdrSchema, PositiveIdrSchema, UuidSchema } from './common.validator.js';

export const SettlementStatusSchema = z.enum(['pending', 'confirmed', 'rejected']);

export const SettlementDtoSchema = z
  .object({
    id: UuidSchema,
    groupId: UuidSchema,
    fromMemberId: UuidSchema,
    toMemberId: UuidSchema,
    amountIdr: PositiveIdrSchema,
    fromWalletId: UuidSchema.nullable(),
    toWalletId: UuidSchema.nullable(),
    status: SettlementStatusSchema,
    note: z.string().nullable(),
    ocrExtractedAmountIdr: PositiveIdrSchema.nullable(),
    ocrRawSnippet: z.string().nullable(),
    createdByUserId: UuidSchema,
    confirmedByUserId: UuidSchema.nullable(),
    confirmedAt: z.string().nullable(),
    createdAt: z.string(),
  })
  .openapi('Settlement');

export const CreateSettlementSchema = z
  .object({
    fromMemberId: UuidSchema.optional(),
    toMemberId: UuidSchema,
    amountIdr: PositiveIdrSchema,
    fromWalletId: UuidSchema.optional(),
    toWalletId: UuidSchema.optional(),
    note: z.string().trim().max(300).optional(),
    ocrExtractedAmountIdr: PositiveIdrSchema.optional(),
    ocrRawSnippet: z.string().trim().max(500).optional(),
  })
  .openapi('CreateSettlementRequest');

export const ConfirmSettlementSchema = z
  .object({
    toWalletId: UuidSchema.optional(),
  })
  .openapi('ConfirmSettlementRequest');

export const MatchCandidatesQuerySchema = z.object({
  amountIdr: z.coerce.number().int().positive().max(9_000_000_000_000_000),
  toleranceIdr: z.coerce.number().int().min(0).max(100_000).default(5000),
});

export const MatchCandidateItemSchema = z.object({
  settlement: SettlementDtoSchema,
  groupName: z.string(),
  fromDisplayName: z.string(),
  toDisplayName: z.string(),
  viewerRole: z.enum(['creditor', 'debtor']),
  exactMatch: z.boolean(),
  amountDiffIdr: NonNegativeIdrSchema,
});

export const MatchCandidatesResponseSchema = z
  .object({
    queriedAmountIdr: PositiveIdrSchema,
    exactMatches: z.array(MatchCandidateItemSchema),
    nearMatches: z.array(MatchCandidateItemSchema),
  })
  .openapi('MatchCandidatesResponse');
