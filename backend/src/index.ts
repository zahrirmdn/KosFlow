import { serve } from '@hono/node-server';
import { swaggerUI } from '@hono/swagger-ui';
import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { Hono } from 'hono';
import { cors } from 'hono/cors';
import type { AppEnv } from './middleware/auth.js';
import { authRoutes } from './routes/auth.routes.js';
import { analyticsRoutes } from './routes/analytics.routes.js';
import { billsRoutes } from './routes/bills.routes.js';
import { budgetsRoutes } from './routes/budgets.routes.js';
import { goalsRoutes } from './routes/goals.routes.js';
import { groupsRoutes } from './routes/groups.routes.js';
import { ocrRoutes } from './routes/ocr.routes.js';
import { groupSettlementsRoutes, settlementsRoutes } from './routes/settlements.routes.js';
import { dashboardRoutes, transactionsRoutes } from './routes/transactions.routes.js';
import { uploadsRoutes } from './routes/uploads.routes.js';
import { walletsRoutes } from './routes/wallets.routes.js';
import { AppError } from './services/errors.js';

const DEFAULT_CORS_ORIGINS = new Set([
  'http://localhost:5173',
  'http://localhost:4173',
  'http://localhost:3000',
]);

function isAllowedCorsOrigin(origin: string): boolean {
  if (!origin) return false;
  if (DEFAULT_CORS_ORIGINS.has(origin)) {
    return true;
  }

  let parsed: URL;
  try {
    parsed = new URL(origin);
  } catch {
    return false;
  }

  const rawEnvOrigins = process.env.CORS_ORIGINS?.trim();
  if (rawEnvOrigins) {
    const allowedEntries = rawEnvOrigins
      .split(',')
      .map((entry) => entry.trim())
      .filter(Boolean);

    for (const entry of allowedEntries) {
      if (entry === '*') {
        return true;
      }
      if (entry.startsWith('https://*.') || entry.startsWith('http://*.') || entry.startsWith('*.')) {
        const cleanPattern = entry.replace(/^https?:\/\//, '');
        const suffix = cleanPattern.slice(1); // e.g. ".vercel.app"
        const protocolMatches = entry.startsWith('http://')
          ? parsed.protocol === 'http:'
          : parsed.protocol === 'https:';
        if (protocolMatches && parsed.hostname.endsWith(suffix)) {
          return true;
        }
      } else if (origin === entry) {
        return true;
      }
    }
    return false;
  }

  // Fallback when CORS_ORIGINS is not set: allow HTTPS Vercel preview/production deployments
  return parsed.protocol === 'https:' && parsed.hostname.endsWith('.vercel.app');
}

const openApiApp = new OpenAPIHono<AppEnv>();

const corsMiddleware = cors({
  origin: (origin) => (isAllowedCorsOrigin(origin) ? origin : null),
  allowMethods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
  allowHeaders: ['Content-Type', 'Authorization', 'Idempotency-Key'],
  maxAge: 86400,
});

openApiApp.use('/api/*', corsMiddleware);
openApiApp.use('/health', corsMiddleware);

// Global error handler for domain errors & unexpected exceptions
openApiApp.onError((err, c) => {
  if (err instanceof AppError) {
    return c.json(
      {
        error: err.code,
        message: err.message,
        ...(err.details ? { details: err.details } : {}),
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

openApiApp.openapi(healthRoute, (c) => {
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
openApiApp.route('/api/v1/auth', authRoutes);
openApiApp.route('/api/v1/wallets', walletsRoutes);
openApiApp.route('/api/v1/transactions', transactionsRoutes);
openApiApp.route('/api/v1/dashboard', dashboardRoutes);
openApiApp.route('/api/v1/groups', groupsRoutes);
openApiApp.route('/api/v1/groups', groupSettlementsRoutes);
openApiApp.route('/api/v1/settlements', settlementsRoutes);
openApiApp.route('/api/v1/budgets', budgetsRoutes);
openApiApp.route('/api/v1/bills', billsRoutes);
openApiApp.route('/api/v1/analytics', analyticsRoutes);
openApiApp.route('/api/v1/goals', goalsRoutes);
openApiApp.route('/api/v1/uploads', uploadsRoutes);
openApiApp.route('/api/v1/ocr', ocrRoutes);

// OpenAPI security scheme & documentation endpoints
openApiApp.openAPIRegistry.registerComponent('securitySchemes', 'BearerAuth', {
  type: 'http',
  scheme: 'bearer',
  bearerFormat: 'JWT',
});

openApiApp.doc('/openapi.json', {
  openapi: '3.0.0',
  info: {
    version: '0.2.0',
    title: 'KosFlow API',
    description:
      'REST API untuk KosFlow (pengelola keuangan pribadi & patungan/talangan kos multi-user). Seluruh nominal Rupiah (IDR) menggunakan integer (BIGINT).',
  },
});

openApiApp.get('/docs', swaggerUI({ url: '/openapi.json' }));

// Explicit Hono root instance for @vercel/hono zero-config entrypoint detection
const app = new Hono();
app.route('/', openApiApp);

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

export default app;
