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
