import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import {
  getMonthlyBudgetsSummary,
  upsertMonthlyBudgets,
} from '../services/budget.service.js';
import {
  BudgetsQuerySchema,
  BudgetsSummaryResponseSchema,
  PutBudgetsRequestSchema,
} from '../validators/budgets.validator.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';

export const budgetsRoutes = new OpenAPIHono<AppEnv>();
budgetsRoutes.use('*', requireAuth);

const getBudgetsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Budgets'],
  summary: 'Ringkasan 5-bucket anggaran bulanan, rollover saldo awal, dan breakdown kategori',
  security: [{ BearerAuth: [] }],
  request: {
    query: BudgetsQuerySchema,
  },
  responses: {
    200: {
      description: 'Ringkasan anggaran 5-bucket',
      content: {
        'application/json': { schema: BudgetsSummaryResponseSchema },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

budgetsRoutes.openapi(getBudgetsRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const summary = await getMonthlyBudgetsSummary(userId, month);
  return c.json(summary, 200);
});

const putBudgetsRoute = createRoute({
  method: 'put',
  path: '/',
  tags: ['Budgets'],
  summary: 'Simpan atau perbarui target anggaran bulanan per kategori',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: PutBudgetsRequestSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Target anggaran berhasil diperbarui',
      content: {
        'application/json': { schema: BudgetsSummaryResponseSchema },
      },
    },
    400: {
      description: 'Input tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Kategori tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

budgetsRoutes.openapi(putBudgetsRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');
  const summary = await upsertMonthlyBudgets(userId, body.month, body.items);
  return c.json(summary, 200);
});
