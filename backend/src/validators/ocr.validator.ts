import { z } from '@hono/zod-openapi';
import { NonNegativeIdrSchema, SignedIdrSchema } from './common.validator.js';

export const MAX_OCR_IMAGE_BASE64_LENGTH = 700_000;

export const AllowedOcrMimeSchema = z.enum(['image/jpeg', 'image/png', 'image/webp']);

export const ParseReceiptRequestSchema = z
  .object({
    imageBase64: z
      .string()
      .trim()
      .min(1, 'Data gambar base64 wajib diisi.')
      .max(
        MAX_OCR_IMAGE_BASE64_LENGTH,
        'Ukuran gambar terlalu besar (maksimal 700.000 karakter base64 / ~500 KB).'
      ),
    mimeType: AllowedOcrMimeSchema,
    categories: z.array(z.string().trim().min(1).max(80)).max(50).optional(),
  })
  .openapi('ParseReceiptRequest');

export const ParsedReceiptItemSchema = z
  .object({
    name: z.string(),
    quantity: z.number().int().min(1),
    unitPriceIdr: NonNegativeIdrSchema,
    subtotalIdr: NonNegativeIdrSchema,
  })
  .openapi('ParsedReceiptItem');

export const ParseReceiptResponseSchema = z
  .object({
    totalAmountIdr: NonNegativeIdrSchema,
    itemsSubtotalIdr: NonNegativeIdrSchema,
    adjustmentIdr: SignedIdrSchema,
    transactionDate: z
      .string()
      .regex(/^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/)
      .nullable(),
    suggestedCategoryName: z.string().nullable(),
    items: z.array(ParsedReceiptItemSchema),
    parserSource: z.literal('ai'),
  })
  .openapi('ParseReceiptResponse');

export type ParseReceiptRequest = z.infer<typeof ParseReceiptRequestSchema>;
export type ParsedReceiptItem = z.infer<typeof ParsedReceiptItemSchema>;
export type ParseReceiptResponse = z.infer<typeof ParseReceiptResponseSchema>;
