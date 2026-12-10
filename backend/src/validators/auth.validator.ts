import { z } from '@hono/zod-openapi';
import { UuidSchema } from './common.validator.js';

export const RegisterSchema = z
  .object({
    name: z.string().trim().min(1).max(100),
    email: z.string().trim().email().toLowerCase(),
    password: z.string().min(8).max(128),
  })
  .openapi('RegisterRequest');

export const LoginSchema = z
  .object({
    email: z.string().trim().email().toLowerCase(),
    password: z.string().min(1).max(128),
  })
  .openapi('LoginRequest');

export const AppleAuthSchema = z
  .object({
    identityToken: z.string().min(1),
    fullName: z.string().trim().min(1).max(100).optional(),
    email: z.string().trim().email().toLowerCase().optional(),
  })
  .openapi('AppleAuthRequest');

export const MAX_AVATAR_DATA_URL_LENGTH = 160_000;

export function isValidAvatarUrl(value: string): boolean {
  const trimmed = value.trim();
  if (trimmed.length === 0) return true;
  if (trimmed.startsWith('https://') && trimmed.length <= 2048) {
    try {
      const parsed = new URL(trimmed);
      return parsed.protocol === 'https:';
    } catch {
      return false;
    }
  }
  if (trimmed.length > MAX_AVATAR_DATA_URL_LENGTH) return false;
  return /^data:image\/(jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=\r\n]+$/i.test(trimmed);
}

export const UserPublicSchema = z
  .object({
    id: UuidSchema,
    name: z.string(),
    email: z.string().nullable(),
    avatarUrl: z.string().nullable(),
    phoneNumber: z.string().nullable(),
    hasPassword: z.boolean(),
    paymentAccountInfo: z.string().nullable(),
    paydayDay: z.number().int().min(1).max(28),
    createdAt: z.string(),
  })
  .openapi('UserPublic');

export const AuthResponseSchema = z
  .object({
    accessToken: z.string(),
    tokenType: z.literal('Bearer'),
    user: UserPublicSchema,
  })
  .openapi('AuthResponse');

export const UpdateMeSchema = z
  .object({
    displayName: z.string().trim().min(1).max(120).optional(),
    phoneNumber: z
      .string()
      .trim()
      .max(32, 'Nomor WhatsApp maksimal 32 karakter.')
      .refine(
        (val) => val.length === 0 || /^[+\d][\d\s-]{5,31}$/.test(val),
        'Format nomor WhatsApp tidak valid.'
      )
      .nullable()
      .optional(),
    avatarUrl: z
      .string()
      .trim()
      .max(
        MAX_AVATAR_DATA_URL_LENGTH,
        'Ukuran foto profil melebihi batas maksimal 160.000 karakter.'
      )
      .refine(
        (val) => isValidAvatarUrl(val),
        'Format avatarUrl harus berupa URL https://... atau data:image/jpeg;base64,...'
      )
      .nullable()
      .optional(),
    paymentAccountInfo: z.string().trim().max(240).nullable().optional(),
    paydayDay: z.number().int().min(1).max(28).optional(),
  })
  .refine(
    (data) =>
      data.displayName !== undefined ||
      data.phoneNumber !== undefined ||
      data.avatarUrl !== undefined ||
      data.paymentAccountInfo !== undefined ||
      data.paydayDay !== undefined,
    { message: 'Minimal satu field profil harus diubah.' }
  )
  .openapi('UpdateMeRequest');

export const ChangePasswordSchema = z
  .object({
    currentPassword: z.string().min(1, 'Kata sandi saat ini wajib diisi.').max(128),
    newPassword: z
      .string()
      .min(8, 'Kata sandi baru minimal 8 karakter.')
      .max(128)
      .refine(
        (val) => /[A-Za-z]/.test(val) && /\d/.test(val),
        'Kata sandi baru harus mengombinasikan huruf dan angka.'
      ),
  })
  .openapi('ChangePasswordRequest');

export const ChangePasswordResponseSchema = z
  .object({
    changed: z.literal(true),
    message: z.string(),
  })
  .openapi('ChangePasswordResponse');

export const UnsettledGroupItemSchema = z
  .object({
    groupId: UuidSchema,
    groupName: z.string(),
    netBalanceIdr: z.number().int(),
  })
  .openapi('UnsettledGroupItem');

export const DeleteAccountResponseSchema = z
  .object({
    deletedUserId: UuidSchema,
    message: z.string(),
  })
  .openapi('DeleteAccountResponse');

export const DeleteAccountConflictSchema = z
  .object({
    error: z.string(),
    message: z.string(),
    details: z
      .object({
        unsettledGroups: z.array(UnsettledGroupItemSchema),
      })
      .optional(),
  })
  .openapi('DeleteAccountConflictResponse');
