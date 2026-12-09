import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, eq } from 'drizzle-orm';
import { db } from '../db/index.js';
import { financialGoals, goalSteps, wallets } from '../db/schema.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { AppError } from '../services/errors.js';
import {
  contributeToGoal,
  getGoalsTrackerOverview,
  getSingleGoalDto,
} from '../services/goals.service.js';
import { ErrorResponseSchema, UuidSchema } from '../validators/common.validator.js';
import {
  ContributeGoalResponseSchema,
  ContributeGoalSchema,
  CreateGoalSchema,
  CreateGoalStepSchema,
  FinancialGoalDtoSchema,
  GoalStepDtoSchema,
  GoalsListResponseSchema,
  GoalsQuerySchema,
  UpdateGoalSchema,
  UpdateGoalStepSchema,
} from '../validators/goals.validator.js';

export const goalsRoutes = new OpenAPIHono<AppEnv>();
goalsRoutes.use('*', requireAuth);

const GoalIdParamSchema = z.object({
  id: UuidSchema,
});

const GoalStepParamsSchema = z.object({
  id: UuidSchema,
  stepId: UuidSchema,
});

async function assertWalletOwned(userId: string, walletId: string) {
  const [wallet] = await db
    .select({ id: wallets.id })
    .from(wallets)
    .where(
      and(
        eq(wallets.id, walletId),
        eq(wallets.userId, userId),
        eq(wallets.isArchived, false)
      )
    )
    .limit(1);

  if (!wallet) {
    throw new AppError(404, 'WalletNotFound', 'Dompet tidak ditemukan.');
  }
}

async function assertGoalOwned(userId: string, goalId: string) {
  const [goal] = await db
    .select()
    .from(financialGoals)
    .where(and(eq(financialGoals.id, goalId), eq(financialGoals.userId, userId)))
    .limit(1);

  if (!goal) {
    throw new AppError(404, 'GoalNotFound', 'Target tabungan tidak ditemukan.');
  }
  return goal;
}

const listGoalsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Goals'],
  summary: 'Ringkasan Savings & Investment Tracker serta daftar target keuangan/hidup',
  security: [{ BearerAuth: [] }],
  request: {
    query: GoalsQuerySchema,
  },
  responses: {
    200: {
      description: 'Ringkasan dan daftar target',
      content: {
        'application/json': { schema: GoalsListResponseSchema },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(listGoalsRoute, async (c) => {
  const userId = c.get('userId');
  const { month } = c.req.valid('query');
  const overview = await getGoalsTrackerOverview(userId, month);
  return c.json(overview, 200);
});

const createGoalRoute = createRoute({
  method: 'post',
  path: '/',
  tags: ['Goals'],
  summary: 'Buat target tabungan atau target hidup baru beserta langkah awal opsional',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateGoalSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Target berhasil dibuat',
      content: {
        'application/json': {
          schema: z.object({ goal: FinancialGoalDtoSchema }),
        },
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
      description: 'Dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(createGoalRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  if (body.walletId) {
    await assertWalletOwned(userId, body.walletId);
  }

  const createdGoalId = await db.transaction(async (tx) => {
    const [created] = await tx
      .insert(financialGoals)
      .values({
        userId,
        areaOfLife: body.areaOfLife,
        title: body.title,
        targetAmountIdr: body.targetAmountIdr,
        currentAmountIdr: 0,
        reward: body.reward ?? null,
        status: body.status ?? 'not_started',
        deadlineDate: body.deadlineDate ? new Date(body.deadlineDate) : null,
        walletId: body.walletId ?? null,
      })
      .returning({ id: financialGoals.id });

    if (body.steps && body.steps.length > 0) {
      await tx.insert(goalSteps).values(
        body.steps.map((step, index) => ({
          goalId: created!.id,
          title: step.title,
          isCompleted: false,
          sortOrder: step.sortOrder ?? index,
        }))
      );
    }

    return created!.id;
  });

  const goal = await getSingleGoalDto(userId, createdGoalId);
  return c.json({ goal }, 201);
});

const updateGoalRoute = createRoute({
  method: 'patch',
  path: '/{id}',
  tags: ['Goals'],
  summary: 'Perbarui detail atau status target',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: UpdateGoalSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Target diperbarui',
      content: {
        'application/json': {
          schema: z.object({ goal: FinancialGoalDtoSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Target atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(updateGoalRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json');

  const existing = await assertGoalOwned(userId, id);

  let nextWalletId = existing.walletId;
  if (body.walletId !== undefined) {
    if (body.walletId === null) {
      nextWalletId = null;
    } else {
      await assertWalletOwned(userId, body.walletId);
      nextWalletId = body.walletId;
    }
  }

  await db
    .update(financialGoals)
    .set({
      areaOfLife: body.areaOfLife ?? existing.areaOfLife,
      title: body.title ?? existing.title,
      targetAmountIdr: body.targetAmountIdr ?? existing.targetAmountIdr,
      reward: body.reward !== undefined ? body.reward : existing.reward,
      status: body.status ?? existing.status,
      deadlineDate:
        body.deadlineDate !== undefined
          ? body.deadlineDate
            ? new Date(body.deadlineDate)
            : null
          : existing.deadlineDate,
      walletId: nextWalletId,
      updatedAt: new Date(),
    })
    .where(and(eq(financialGoals.id, id), eq(financialGoals.userId, userId)));

  const goal = await getSingleGoalDto(userId, id);
  return c.json({ goal }, 200);
});

const deleteGoalRoute = createRoute({
  method: 'delete',
  path: '/{id}',
  tags: ['Goals'],
  summary: 'Hapus target milik user',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalIdParamSchema,
  },
  responses: {
    200: {
      description: 'Target dihapus',
      content: {
        'application/json': {
          schema: z.object({ deleted: z.boolean(), id: UuidSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Target tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(deleteGoalRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');

  const [deleted] = await db
    .delete(financialGoals)
    .where(and(eq(financialGoals.id, id), eq(financialGoals.userId, userId)))
    .returning({ id: financialGoals.id });

  if (!deleted) {
    throw new AppError(404, 'GoalNotFound', 'Target tabungan tidak ditemukan.');
  }

  return c.json({ deleted: true, id: deleted.id }, 200);
});

const createGoalStepRoute = createRoute({
  method: 'post',
  path: '/{id}/steps',
  tags: ['Goals'],
  summary: 'Tambah langkah checklist pada target',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateGoalStepSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Langkah berhasil ditambahkan',
      content: {
        'application/json': {
          schema: z.object({ step: GoalStepDtoSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Target tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(createGoalStepRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json');

  await assertGoalOwned(userId, id);

  const [created] = await db
    .insert(goalSteps)
    .values({
      goalId: id,
      title: body.title,
      isCompleted: false,
      sortOrder: body.sortOrder ?? 0,
    })
    .returning();

  return c.json(
    {
      step: {
        id: created!.id,
        goalId: created!.goalId,
        title: created!.title,
        isCompleted: created!.isCompleted,
        sortOrder: created!.sortOrder,
        createdAt: created!.createdAt.toISOString(),
      },
    },
    201
  );
});

const updateGoalStepRoute = createRoute({
  method: 'patch',
  path: '/{id}/steps/{stepId}',
  tags: ['Goals'],
  summary: 'Toggle selesai atau ubah langkah checklist target',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalStepParamsSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: UpdateGoalStepSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Langkah diperbarui',
      content: {
        'application/json': {
          schema: z.object({ step: GoalStepDtoSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Target atau langkah tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(updateGoalStepRoute, async (c) => {
  const userId = c.get('userId');
  const { id, stepId } = c.req.valid('param');
  const body = c.req.valid('json');

  await assertGoalOwned(userId, id);

  const [existing] = await db
    .select()
    .from(goalSteps)
    .where(and(eq(goalSteps.id, stepId), eq(goalSteps.goalId, id)))
    .limit(1);

  if (!existing) {
    throw new AppError(404, 'GoalStepNotFound', 'Langkah target tidak ditemukan.');
  }

  const [updated] = await db
    .update(goalSteps)
    .set({
      title: body.title ?? existing.title,
      isCompleted: body.isCompleted ?? existing.isCompleted,
      sortOrder: body.sortOrder ?? existing.sortOrder,
    })
    .where(and(eq(goalSteps.id, stepId), eq(goalSteps.goalId, id)))
    .returning();

  return c.json(
    {
      step: {
        id: updated!.id,
        goalId: updated!.goalId,
        title: updated!.title,
        isCompleted: updated!.isCompleted,
        sortOrder: updated!.sortOrder,
        createdAt: updated!.createdAt.toISOString(),
      },
    },
    200
  );
});

const deleteGoalStepRoute = createRoute({
  method: 'delete',
  path: '/{id}/steps/{stepId}',
  tags: ['Goals'],
  summary: 'Hapus langkah checklist target',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalStepParamsSchema,
  },
  responses: {
    200: {
      description: 'Langkah dihapus',
      content: {
        'application/json': {
          schema: z.object({ deleted: z.boolean(), id: UuidSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    404: {
      description: 'Target atau langkah tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(deleteGoalStepRoute, async (c) => {
  const userId = c.get('userId');
  const { id, stepId } = c.req.valid('param');

  await assertGoalOwned(userId, id);

  const [deleted] = await db
    .delete(goalSteps)
    .where(and(eq(goalSteps.id, stepId), eq(goalSteps.goalId, id)))
    .returning({ id: goalSteps.id });

  if (!deleted) {
    throw new AppError(404, 'GoalStepNotFound', 'Langkah target tidak ditemukan.');
  }

  return c.json({ deleted: true, id: deleted.id }, 200);
});

const contributeGoalRoute = createRoute({
  method: 'post',
  path: '/{id}/contribute',
  tags: ['Goals'],
  summary: 'Setor dana atomik ke target tabungan/investasi dengan dukungan Idempotency-Key',
  security: [{ BearerAuth: [] }],
  request: {
    params: GoalIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: ContributeGoalSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Setoran dana berhasil dicatat',
      content: {
        'application/json': { schema: ContributeGoalResponseSchema },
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
      description: 'Target atau dompet tidak ditemukan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

goalsRoutes.openapi(contributeGoalRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json');
  const headerIdempotencyKey = c.req.header('Idempotency-Key')?.trim() || null;

  const result = await contributeToGoal({
    userId,
    goalId: id,
    amountIdr: body.amountIdr,
    walletId: body.walletId ?? null,
    note: body.note ?? null,
    idempotencyKey: body.idempotencyKey ?? headerIdempotencyKey,
  });

  return c.json(result, 201);
});
