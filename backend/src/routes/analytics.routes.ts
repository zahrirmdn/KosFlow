import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { getMonthlyTopSpendingAnalytics } from '../services/budget.service.js';
import {
  AnalyticsMonthlyQuerySchema,
  MonthlyAnalyticsResponseSchema,
} from '../validators/analytics.validator.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';

export const analyticsRoutes = new OpenAPIHono<AppEnv>();
analyticsRoutes.use('*', requireAuth);

const getMonthlyAnalyticsRoute = createRoute({
  method: 'get',
  path: '/monthly',
  tags: ['Analytics'],
  summary: 'Top Spending Categories bulan terpilih berbasis personalShareIdr',
  security: [{ BearerAuth: [] }],
  request: {
    query: AnalyticsMonthlyQuerySchema,
  },
  responses: {
    200: {
      description: 'Analitik pengeluaran terbesar bulanan',
      content: {
        'application/json': { schema: MonthlyAnalyticsResponseSchema },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

analyticsRoutes.openapi(getMonthlyAnalyticsRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const analytics = await getMonthlyTopSpendingAnalytics(userId, month);
  return c.json(analytics, 200);
});
