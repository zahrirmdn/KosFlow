import { z } from '@hono/zod-openapi';

export const PositiveIdrSchema = z
  .number()
  .int()
  .positive()
  .max(9_000_000_000_000_000)
  .openapi({
    description: 'Nominal Rupiah (IDR) dalam bilangan bulat positif (BIGINT)',
    example: 50000,
  });

export const SignedIdrSchema = z
  .number()
  .int()
  .min(-9_000_000_000_000_000)
  .max(9_000_000_000_000_000)
  .openapi({
    description: 'Nominal Rupiah (IDR) dalam bilangan bulat bertanda (BIGINT)',
    example: 150000,
  });

export const NonNegativeIdrSchema = z
  .number()
  .int()
  .min(0)
  .max(9_000_000_000_000_000)
  .openapi({
    description: 'Nominal Rupiah (IDR) non-negatif dalam bilangan bulat (BIGINT)',
    example: 0,
  });

export const UuidSchema = z.string().uuid();

export const MonthKeySchema = z
  .string()
  .regex(/^\d{4}-(0[1-9]|1[0-2])$/, 'Format bulan harus YYYY-MM (contoh: 2026-12)')
  .openapi({
    description: 'Periode bulan kalender (YYYY-MM)',
    example: '2026-12',
  });

export const ErrorResponseSchema = z
  .object({
    error: z.string(),
    message: z.string(),
  })
  .openapi('ErrorResponse');
