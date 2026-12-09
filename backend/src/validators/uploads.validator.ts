import { z } from '@hono/zod-openapi';

export const MAX_RECEIPT_UPLOAD_BYTES = 512_000;

export const AllowedReceiptMimeSchema = z.enum([
  'image/jpeg',
  'image/png',
  'image/webp',
]);

export const PresignUploadRequestSchema = z
  .object({
    contentType: AllowedReceiptMimeSchema,
    sizeBytes: z
      .number()
      .int()
      .positive()
      .max(MAX_RECEIPT_UPLOAD_BYTES, 'Ukuran file maksimal 500 KB (512.000 byte).'),
    filename: z.string().trim().max(180).optional(),
  })
  .openapi('PresignUploadRequest');

export const PresignUploadResponseSchema = z
  .object({
    uploadUrl: z.string().url(),
    objectKey: z.string(),
    publicUrl: z.string().nullable(),
    expiresInSeconds: z.number().int(),
  })
  .openapi('PresignUploadResponse');
