import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { parseReceiptWithGemini } from '../services/receipt-ocr.service.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';
import {
  ParseReceiptRequestSchema,
  ParseReceiptResponseSchema,
} from '../validators/ocr.validator.js';

export const ocrRoutes = new OpenAPIHono<AppEnv>();
ocrRoutes.use('*', requireAuth);

const parseReceiptRoute = createRoute({
  method: 'post',
  path: '/parse-receipt',
  tags: ['OCR'],
  summary: 'Ekstrak nominal, tanggal, kategori, dan rincian item struk via Gemini Flash (in-memory)',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: { 'application/json': { schema: ParseReceiptRequestSchema } },
    },
  },
  responses: {
    200: {
      description: 'Hasil parsing struk terstruktur setelah deterministic integer sanity check',
      content: { 'application/json': { schema: ParseReceiptResponseSchema } },
    },
    400: {
      description: 'Payload tidak valid atau ukuran gambar melebihi batas',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    503: {
      description: 'AI OCR belum dikonfigurasi atau terkena rate limit; klien harus fallback ke OCR lokal',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

ocrRoutes.openapi(parseReceiptRoute, async (c) => {
  const body = c.req.valid('json');
  const parsed = await parseReceiptWithGemini({
    imageBase64: body.imageBase64,
    mimeType: body.mimeType,
    categories: body.categories,
  });

  return c.json(parsed, 200);
});
