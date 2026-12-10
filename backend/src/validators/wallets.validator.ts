import { z } from '@hono/zod-openapi';
import { SignedIdrSchema, UuidSchema } from './common.validator.js';

export const WalletTypeSchema = z.enum(['cash', 'bank', 'ewallet']);

const CardNumberInputSchema = z
  .string()
  .trim()
  .max(24, 'Nomor kartu maksimal 24 karakter.')
  .refine(
    (val) => {
      if (val.length === 0) return true;
      if (!/^[0-9\s-]+$/.test(val)) return false;
      const digits = val.replace(/[\s-]+/g, '');
      return digits.length >= 4 && digits.length <= 19;
    },
    { message: 'Nomor kartu harus terdiri dari 4–19 digit angka.' }
  );

const InstitutionCodeInputSchema = z
  .string()
  .trim()
  .max(32)
  .regex(/^[a-z0-9_-]*$/, 'Kode institusi hanya boleh huruf kecil, angka, garis bawah, atau tanda hubung.');

export function normalizeOptionalInstitutionCode(raw: string | null | undefined): string | null | undefined {
  if (raw === undefined) return undefined;
  if (raw === null) return null;
  const trimmed = raw.trim().toLowerCase();
  return trimmed.length > 0 ? trimmed : null;
}

export function normalizeOptionalCardNumber(raw: string | null | undefined): string | null | undefined {
  if (raw === undefined) return undefined;
  if (raw === null) return null;
  const digits = raw.replace(/[\s-]+/g, '').trim();
  return digits.length > 0 ? digits : null;
}

export const WalletSchema = z
  .object({
    id: UuidSchema,
    userId: UuidSchema,
    name: z.string(),
    type: WalletTypeSchema,
    institutionCode: z.string().nullable(),
    cardNumber: z.string().nullable(),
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
    institutionCode: InstitutionCodeInputSchema.nullable().optional(),
    cardNumber: CardNumberInputSchema.nullable().optional(),
    initialBalanceIdr: SignedIdrSchema.default(0),
    isDefault: z.boolean().default(false),
  })
  .openapi('CreateWalletRequest');

export const UpdateWalletSchema = z
  .object({
    name: z.string().trim().min(1).max(60).optional(),
    type: WalletTypeSchema.optional(),
    institutionCode: InstitutionCodeInputSchema.nullable().optional(),
    cardNumber: CardNumberInputSchema.nullable().optional(),
    isDefault: z.boolean().optional(),
    isArchived: z.boolean().optional(),
  })
  .openapi('UpdateWalletRequest');

export const WalletIdParamSchema = z.object({
  id: UuidSchema,
});

export const WalletListQuerySchema = z.object({
  includeArchived: z.enum(['true', 'false']).optional(),
});
