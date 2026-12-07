import { z } from '@hono/zod-openapi';
import { SignedIdrSchema, UuidSchema } from './common.validator.js';

export const WalletTypeSchema = z.enum(['cash', 'bank', 'ewallet']);

export const WalletSchema = z
  .object({
    id: UuidSchema,
    userId: UuidSchema,
    name: z.string(),
    type: WalletTypeSchema,
    balanceIdr: SignedIdrSchema,
    isDefault: z.boolean(),
    isArchived: z.boolean(),
    createdAt: z.string(),
    updatedAt: z.string(),
  })
  .openapi('Wallet');

export const CreateWalletSchema = z
  .object({
    name: z.string().trim().min(1).max(60),
    type: WalletTypeSchema.default('bank'),
    initialBalanceIdr: SignedIdrSchema.default(0),
    isDefault: z.boolean().default(false),
  })
  .openapi('CreateWalletRequest');

export const UpdateWalletSchema = z
  .object({
    name: z.string().trim().min(1).max(60).optional(),
    type: WalletTypeSchema.optional(),
    isDefault: z.boolean().optional(),
    isArchived: z.boolean().optional(),
  })
  .openapi('UpdateWalletRequest');

export const WalletIdParamSchema = z.object({
  id: UuidSchema,
});
