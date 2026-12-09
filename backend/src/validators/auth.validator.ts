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

export const UserPublicSchema = z
  .object({
    id: UuidSchema,
    name: z.string(),
    email: z.string().nullable(),
    avatarUrl: z.string().nullable(),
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
    paymentAccountInfo: z.string().trim().max(240).nullable().optional(),
    paydayDay: z.number().int().min(1).max(28).optional(),
  })
  .refine(
    (data) =>
      data.displayName !== undefined ||
      data.paymentAccountInfo !== undefined ||
      data.paydayDay !== undefined,
    { message: 'Minimal satu field profil harus diubah.' }
  )
  .openapi('UpdateMeRequest');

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
