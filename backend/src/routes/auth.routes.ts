import { OpenAPIHono, createRoute } from '@hono/zod-openapi';
import bcrypt from 'bcryptjs';
import { eq } from 'drizzle-orm';
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { db } from '../db/index.js';
import { users } from '../db/schema.js';
import { requireAuth, signAccessToken, type AppEnv } from '../middleware/auth.js';
import { authRateLimiter } from '../middleware/rate-limit.js';
import {
  changeUserPassword,
  deleteUserAccount,
  getUserProfile,
  updateUserProfile,
} from '../services/account.service.js';
import { AppError } from '../services/errors.js';
import {
  AppleAuthSchema,
  AuthResponseSchema,
  ChangePasswordResponseSchema,
  ChangePasswordSchema,
  DeleteAccountConflictSchema,
  DeleteAccountResponseSchema,
  LoginSchema,
  RegisterSchema,
  UpdateMeSchema,
  UserPublicSchema,
} from '../validators/auth.validator.js';
import { ErrorResponseSchema } from '../validators/common.validator.js';

const APPLE_JWKS = createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys'));

function serializeUser(user: typeof users.$inferSelect) {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    avatarUrl: user.avatarUrl ?? null,
    phoneNumber: user.phoneNumber ?? null,
    hasPassword: Boolean(user.passwordHash),
    paymentAccountInfo: user.paymentAccountInfo ?? null,
    paydayDay: user.paydayDay ?? 1,
    createdAt: user.createdAt.toISOString(),
  };
}

export const authRoutes = new OpenAPIHono<AppEnv>();

authRoutes.use('/register', authRateLimiter);
authRoutes.use('/login', authRateLimiter);
authRoutes.use('/apple', authRateLimiter);
authRoutes.use('/me', requireAuth);
authRoutes.use('/change-password', requireAuth);
authRoutes.use('/account', requireAuth);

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

const getMeRoute = createRoute({
  method: 'get',
  path: '/me',
  tags: ['Auth'],
  summary: 'Ambil profil pengguna terautentikasi',
  security: [{ BearerAuth: [] }],
  responses: {
    200: {
      description: 'Profil pengguna',
      content: { 'application/json': { schema: UserPublicSchema } },
    },
    401: {
      description: 'Tidak terautentikasi',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(getMeRoute, async (c) => {
  const user = await getUserProfile(c.get('userId'));
  return c.json(serializeUser(user), 200);
});

const updateMeRoute = createRoute({
  method: 'patch',
  path: '/me',
  tags: ['Auth'],
  summary: 'Perbarui nama tampilan, info rekening tujuan, atau tanggal gajian (paydayDay)',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: { 'application/json': { schema: UpdateMeSchema } },
    },
  },
  responses: {
    200: {
      description: 'Profil berhasil diperbarui',
      content: { 'application/json': { schema: UserPublicSchema } },
    },
    400: {
      description: 'Validasi gagal',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Tidak terautentikasi',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(updateMeRoute, async (c) => {
  const body = c.req.valid('json');
  const updated = await updateUserProfile(c.get('userId'), body);
  return c.json(serializeUser(updated), 200);
});

const changePasswordRoute = createRoute({
  method: 'post',
  path: '/change-password',
  tags: ['Auth'],
  summary: 'Ubah kata sandi akun yang memiliki password login',
  security: [{ BearerAuth: [] }],
  request: {
    body: {
      required: true,
      content: { 'application/json': { schema: ChangePasswordSchema } },
    },
  },
  responses: {
    200: {
      description: 'Kata sandi berhasil diperbarui',
      content: { 'application/json': { schema: ChangePasswordResponseSchema } },
    },
    400: {
      description: 'Validasi gagal atau akun Apple-only tanpa kata sandi',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
    401: {
      description: 'Kata sandi saat ini salah atau tidak terautentikasi',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(changePasswordRoute, async (c) => {
  const body = c.req.valid('json');
  await changeUserPassword(c.get('userId'), body);
  return c.json(
    {
      changed: true as const,
      message: 'Kata sandi berhasil diperbarui.',
    },
    200
  );
});

const deleteAccountRoute = createRoute({
  method: 'delete',
  path: '/account',
  tags: ['Auth'],
  summary: 'Hapus akun pengguna secara permanen (blokir 409 jika masih ada saldo grup belum lunas)',
  security: [{ BearerAuth: [] }],
  responses: {
    200: {
      description: 'Akun dihapus dan riwayat grup dianonimkan',
      content: { 'application/json': { schema: DeleteAccountResponseSchema } },
    },
    409: {
      description: 'Masih ada saldo utang atau piutang grup yang belum lunas',
      content: { 'application/json': { schema: DeleteAccountConflictSchema } },
    },
    401: {
      description: 'Tidak terautentikasi',
      content: { 'application/json': { schema: ErrorResponseSchema } },
    },
  },
});

authRoutes.openapi(deleteAccountRoute, async (c) => {
  const result = await deleteUserAccount(c.get('userId'));
  return c.json(
    {
      deletedUserId: result.deletedUserId,
      message: 'Akun berhasil dihapus secara permanen.',
    },
    200
  );
});
