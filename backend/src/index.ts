import { serve } from '@hono/node-server';
import { swaggerUI } from '@hono/swagger-ui';
import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { cors } from 'hono/cors';
import { handle } from 'hono/vercel';
import type { AppEnv } from './middleware/auth.js';
import { authRoutes } from './routes/auth.routes.js';
import { groupsRoutes } from './routes/groups.routes.js';
import { groupSettlementsRoutes, settlementsRoutes } from './routes/settlements.routes.js';
import { dashboardRoutes, transactionsRoutes } from './routes/transactions.routes.js';
import { walletsRoutes } from './routes/wallets.routes.js';
import { AppError } from './services/errors.js';

const app = new OpenAPIHono<AppEnv>();

app.use('/api/*', cors());

// Global error handler for domain errors & unexpected exceptions
app.onError((err, c) => {
  if (err instanceof AppError) {
    return c.json(
      {
        error: err.code,
        message: err.message,
      },
      err.statusCode
    );
  }

  console.error('[KosFlow API Error]', err);
  return c.json(
    {
      error: 'InternalServerError',
      message: 'Terjadi kesalahan internal pada server.',
    },
    500
  );
});

// Healthcheck
const HealthResponseSchema = z.object({
  status: z.literal('ok'),
  service: z.string(),
  timestamp: z.string(),
});

const healthRoute = createRoute({
  method: 'get',
  path: '/health',
  tags: ['System'],
  summary: 'Healthcheck endpoint',
  responses: {
    200: {
      description: 'Service is healthy',
      content: {
        'application/json': {
          schema: HealthResponseSchema,
        },
      },
    },
  },
});

app.openapi(healthRoute, (c) => {
  return c.json(
    {
      status: 'ok' as const,
      service: 'kosflow-backend',
      timestamp: new Date().toISOString(),
    },
    200
  );
});

// Mount API v1 routes
app.route('/api/v1/auth', authRoutes);
app.route('/api/v1/wallets', walletsRoutes);
app.route('/api/v1/transactions', transactionsRoutes);
app.route('/api/v1/dashboard', dashboardRoutes);
app.route('/api/v1/groups', groupsRoutes);
app.route('/api/v1/groups', groupSettlementsRoutes);
app.route('/api/v1/settlements', settlementsRoutes);

// OpenAPI security scheme & documentation endpoints
app.openAPIRegistry.registerComponent('securitySchemes', 'BearerAuth', {
  type: 'http',
  scheme: 'bearer',
  bearerFormat: 'JWT',
});

app.doc('/openapi.json', {
  openapi: '3.0.0',
  info: {
    version: '0.1.0',
    title: 'KosFlow API',
    description:
      'REST API untuk KosFlow (pengelola keuangan pribadi & patungan/talangan kos multi-user). Seluruh nominal Rupiah (IDR) menggunakan integer (BIGINT).',
  },
});

app.get('/docs', swaggerUI({ url: '/openapi.json' }));

if (!process.env.VERCEL) {
  const port = Number(process.env.PORT ?? 3000);

  serve(
    {
      fetch: app.fetch,
      port,
    },
    (info) => {
      console.log(`KosFlow backend listening on http://localhost:${info.port}`);
    }
  );
}

export { app };
export default handle(app);
