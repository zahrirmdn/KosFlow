import { OpenAPIHono, createRoute, z } from '@hono/zod-openapi';
import { and, asc, desc, eq } from 'drizzle-orm';
import { db } from '../db/index.js';
import { wallets } from '../db/schema.js';
import { requireAuth, type AppEnv } from '../middleware/auth.js';
import { AppError } from '../services/errors.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';
import {
  CreateWalletSchema,
  UpdateWalletSchema,
  WalletIdParamSchema,
  WalletListQuerySchema,
  WalletSchema,
  normalizeOptionalCardNumber,
  normalizeOptionalInstitutionCode,
} from '../validators/wallets.validator.js';

function serializeWallet(wallet: typeof wallets.$inferSelect) {
  return {
    id: wallet.id,
    userId: wallet.userId,
    name: wallet.name,
    type: wallet.type,
    institutionCode: wallet.institutionCode ?? null,
    cardNumber: wallet.cardNumber ?? null,
    balanceIdr: wallet.balanceIdr,
    isDefault: wallet.isDefault,
    isArchived: wallet.isArchived,
    createdAt: wallet.createdAt.toISOString(),
    updatedAt: wallet.updatedAt.toISOString(),
  };
}

export const walletsRoutes = new OpenAPIHono<AppEnv>();

walletsRoutes.use('*', requireAuth);

const listWalletsRoute = createRoute({
  method: 'get',
  path: '/',
  tags: ['Wallets'],
  summary: 'Daftar dompet milik user (default aktif saja, dukung ?includeArchived=true)',
  security: [{ BearerAuth: [] }],
  request: {
    query: WalletListQuerySchema,
  },
  responses: {
    200: {
      description: 'Daftar dompet user',
      content: {
        'application/json': {
          schema: z.object({ wallets: z.array(WalletSchema) }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

walletsRoutes.openapi(listWalletsRoute, async (c) => {
  const userId = c.get('userId');
  const query = c.req.valid('query');
  const includeArchived = query.includeArchived === 'true';

  const rows = await db
    .select()
    .from(wallets)
    .where(
      includeArchived
        ? eq(wallets.userId, userId)
        : and(eq(wallets.userId, userId), eq(wallets.isArchived, false))
    )
    .orderBy(asc(wallets.isArchived), desc(wallets.isDefault), asc(wallets.createdAt));

  return c.json({ wallets: rows.map(serializeWallet) }, 200);
});

const createWalletRoute = createRoute({
  method: 'post',
  path: '/',
  tags: ['Wallets'],
  summary: 'Buat dompet baru (mendukung isDefault, institutionCode, dan cardNumber opsional)',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: CreateWalletSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Dompet berhasil dibuat',
      content: {
        'application/json': {
          schema: z.object({ wallet: WalletSchema }),
        },
      },
    },
    401: {
      description: 'Unauthorized',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

walletsRoutes.openapi(createWalletRoute, async (c) => {
  const userId = c.get('userId');
  const body = c.req.valid('json');

  const created = await db.transaction(async (tx) => {
    if (body.isDefault) {
      await tx
        .update(wallets)
        .set({ isDefault: false, updatedAt: new Date() })
        .where(and(eq(wallets.userId, userId), eq(wallets.isDefault, true)));
    }

    const [row] = await tx
      .insert(wallets)
      .values({
        userId,
        name: body.name,
        type: body.type,
        institutionCode: normalizeOptionalInstitutionCode(body.institutionCode) ?? null,
        cardNumber: normalizeOptionalCardNumber(body.cardNumber) ?? null,
        balanceIdr: body.initialBalanceIdr,
        isDefault: body.isDefault,
      })
      .returning();

    return row!;
  });

  return c.json({ wallet: serializeWallet(created) }, 201);
});

const updateWalletRoute = createRoute({
  method: 'patch',
  path: '/{id}',
  tags: ['Wallets'],
  summary: 'Perbarui dompet milik user',
  security: [{ BearerAuth: [] }],
  request: {
    params: WalletIdParamSchema,
    body: {
      required: true,
      content: {
        'application/json': { schema: UpdateWalletSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Dompet berhasil diperbarui',
      content: {
        'application/json': {
          schema: z.object({ wallet: WalletSchema }),
        },
      },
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

walletsRoutes.openapi(updateWalletRoute, async (c) => {
  const userId = c.get('userId');
  const { id } = c.req.valid('param');
  const body = c.req.valid('json');

  const updated = await db.transaction(async (tx) => {
    const [existing] = await tx
      .select()
      .from(wallets)
      .where(and(eq(wallets.id, id), eq(wallets.userId, userId)))
      .for('update')
      .limit(1);

    if (!existing) {
      throw new AppError(404, 'WalletNotFound', 'Dompet tidak ditemukan.');
    }

    const willArchive = body.isArchived === true;
    const nextIsDefault = willArchive ? false : (body.isDefault ?? existing.isDefault);

    if (nextIsDefault && !existing.isDefault) {
      await tx
        .update(wallets)
        .set({ isDefault: false, updatedAt: new Date() })
        .where(and(eq(wallets.userId, userId), eq(wallets.isDefault, true)));
    }

    const nextInstitutionCode = normalizeOptionalInstitutionCode(body.institutionCode);
    const nextCardNumber = normalizeOptionalCardNumber(body.cardNumber);

    const [row] = await tx
      .update(wallets)
      .set({
        name: body.name ?? existing.name,
        type: body.type ?? existing.type,
        institutionCode: nextInstitutionCode !== undefined ? nextInstitutionCode : existing.institutionCode,
        cardNumber: nextCardNumber !== undefined ? nextCardNumber : existing.cardNumber,
        isDefault: nextIsDefault,
        isArchived: body.isArchived ?? existing.isArchived,
        updatedAt: new Date(),
      })
      .where(and(eq(wallets.id, id), eq(wallets.userId, userId)))
      .returning();

    return row!;
  });

  return c.json({ wallet: serializeWallet(updated) }, 200);
});
