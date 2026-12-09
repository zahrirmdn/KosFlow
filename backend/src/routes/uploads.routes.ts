import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import { generatePresignedReceiptUpload } from '../lib/r2-presign.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';
import {
  PresignUploadRequestSchema,
  PresignUploadResponseSchema,
} from '../validators/uploads.validator.js';

export const uploadsRoutes = new OpenAPIHono<AppEnv>();
uploadsRoutes.use('*', requireAuth);

const presignUploadRoute = createRoute({
  method: 'post',
  path: '/presign',
  tags: ['Uploads'],
  summary: 'Buat presigned PUT URL Cloudflare R2 untuk foto struk/bukti transfer (<= 500 KB)',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: { 'application/json': { schema: PresignUploadRequestSchema } },
    },
  },
  responses: {
    200: {
      description: 'Presigned upload URL siap digunakan',
      content: { 'application/json': { schema: PresignUploadResponseSchema } },
    },
    400: {
      description: 'MIME atau ukuran file tidak memenuhi syarat',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    503: {
      description: 'Cloudflare R2 belum dikonfigurasi pada environment server',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

uploadsRoutes.openapi(presignUploadRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  const presigned = generatePresignedReceiptUpload({
    userId,
    contentType: body.contentType,
    sizeBytes: body.sizeBytes,
    filename: body.filename,
  });

  return c.json(presigned, 200);
});
