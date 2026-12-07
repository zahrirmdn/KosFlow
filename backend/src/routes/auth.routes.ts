import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import bcrypt from 'bcryptjs';
import { eq } from 'drizzle-orm';
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { db } from '../db/index.js';
import { users } from '../db/schema.js';
import { signAccessToken, type AppEnv } from '../middleware/auth.js';
import { authRateLimiter } from '../middleware/rate-limit.js';
import { AppError } from '../services/errors.js';
import {
  AppleAuthSchema,
  AuthResponseSchema,
  LoginSchema,
  RegisterSchema,
} from '../validators/auth.validator.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';

const APPLE_JWKS = createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys'));

function serializeUser(user: typeof users.$inferSelect) {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    avatarUrl: user.avatarUrl,
    createdAt: user.createdAt.toISOString(),
  };
}

export const authRoutes = new OpenAPIHono<AppEnv>();

authRoutes.use('*', authRateLimiter);

const registerRoute = createRoute({
  method: 'post',
  path: '/register',
  tags: ['Auth'],
  summary: 'Registrasi akun email & password baru',
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: RegisterSchema },
      },
    },
  },
  responses: {
    201: {
      description: 'Akun berhasil dibuat',
      content: { 'application/json': { schema: AuthResponseSchema } },
    },
    409: {
      description: 'Email sudah terdaftar',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    429: {
      description: 'Terlalu banyak permintaan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(registerRoute, async (c) => {
  const { name, email, password } = c.req.valid('json');

  const [existing] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.email, email))
    .limit(1);

  if (existing) {
    throw new AppError(409, 'EmailAlreadyExists', 'Email sudah terdaftar.');
  }

  const passwordHash = await bcrypt.hash(password, 12);

  const [created] = await db
    .insert(users)
    .values({
      name,
      email,
      passwordHash,
    })
    .returning();

  const accessToken = await signAccessToken(created!.id);

  return c.json(
    {
      accessToken,
      tokenType: 'Bearer' as const,
      user: serializeUser(created!),
    },
    201
  );
});

const loginRoute = createRoute({
  method: 'post',
  path: '/login',
  tags: ['Auth'],
  summary: 'Login dengan email & password',
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: LoginSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Login berhasil',
      content: { 'application/json': { schema: AuthResponseSchema } },
    },
    401: {
      description: 'Kredensial tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    429: {
      description: 'Terlalu banyak permintaan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(loginRoute, async (c) => {
  const { email, password } = c.req.valid('json');

  const [user] = await db
    .select()
    .from(users)
    .where(eq(users.email, email))
    .limit(1);

  if (!user || !user.passwordHash) {
    throw new AppError(401, 'InvalidCredentials', 'Email atau password salah.');
  }

  const valid = await bcrypt.compare(password, user.passwordHash);
  if (!valid) {
    throw new AppError(401, 'InvalidCredentials', 'Email atau password salah.');
  }

  const accessToken = await signAccessToken(user.id);

  return c.json(
    {
      accessToken,
      tokenType: 'Bearer' as const,
      user: serializeUser(user),
    },
    200
  );
});

const appleAuthRoute = createRoute({
  method: 'post',
  path: '/apple',
  tags: ['Auth'],
  summary: 'Login atau registrasi menggunakan Sign in with Apple',
  request: {
    body: {
      required: true,
      content: {
        'application/json': { schema: AppleAuthSchema },
      },
    },
  },
  responses: {
    200: {
      description: 'Autentikasi Apple berhasil',
      content: { 'application/json': { schema: AuthResponseSchema } },
    },
    401: {
      description: 'Apple identity token tidak valid',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    429: {
      description: 'Terlalu banyak permintaan',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(appleAuthRoute, async (c) => {
  const { identityToken, fullName, email: bodyEmail } = c.req.valid('json');

  let appleSub: string;
  let tokenEmail: string | undefined;
  let tokenEmailVerified = false;

  try {
    const verifyOptions: { issuer: string; audience?: string } = {
      issuer: 'https://appleid.apple.com',
    };
    if (process.env.APPLE_CLIENT_ID) {
      verifyOptions.audience = process.env.APPLE_CLIENT_ID;
    }

    const { payload } = await jwtVerify(identityToken, APPLE_JWKS, verifyOptions);
    if (!payload.sub || typeof payload.sub !== 'string') {
      throw new Error('Missing Apple subject');
    }
    appleSub = payload.sub;
    if (typeof payload.email === 'string') {
      tokenEmail = payload.email.toLowerCase();
    }
    tokenEmailVerified =
      payload.email_verified === true || payload.email_verified === 'true';
  } catch {
    throw new AppError(401, 'InvalidAppleToken', 'Apple identity token tidak valid.');
  }

  let [user] = await db
    .select()
    .from(users)
    .where(eq(users.appleSub, appleSub))
    .limit(1);

  if (!user && tokenEmail && tokenEmailVerified) {
    const [existingByEmail] = await db
      .select()
      .from(users)
      .where(eq(users.email, tokenEmail))
      .limit(1);

    if (existingByEmail) {
      const [linked] = await db
        .update(users)
        .set({ appleSub, updatedAt: new Date() })
        .where(eq(users.id, existingByEmail.id))
        .returning();
      user = linked;
    }
  }

  if (!user) {
    const resolvedEmail = tokenEmail ?? bodyEmail ?? null;
    const resolvedName = fullName ?? (resolvedEmail ? resolvedEmail.split('@')[0]! : 'Pengguna Apple');

    const [created] = await db
      .insert(users)
      .values({
        name: resolvedName,
        email: resolvedEmail,
        appleSub,
      })
      .returning();
    user = created;
  }

  const accessToken = await signAccessToken(user!.id);

  return c.json(
    {
      accessToken,
      tokenType: 'Bearer' as const,
      user: serializeUser(user!),
    },
    200
  );
});
