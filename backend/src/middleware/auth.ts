import type { Context, MiddlewareHandler } from 'hono';
import { SignJWT, jwtVerify } from 'jose';

export type AppVariables = {
  userId: string;
};

export type AppEnv = {
  Variables: AppVariables;
};

const JWT_ISSUER = 'kosflow-api';
const JWT_AUDIENCE = 'kosflow-ios';
const ACCESS_TOKEN_TTL = '7d';

function getJwtSecretBytes(): Uint8Array {
  const secret = process.env.JWT_SECRET;
  if (!secret || secret.trim().length < 16) {
    throw new Error('JWT_SECRET environment variable must be set (minimum 16 characters).');
  }
  return new TextEncoder().encode(secret);
}

export async function signAccessToken(userId: string): Promise<string> {
  const secret = getJwtSecretBytes();
  return new SignJWT({})
    .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
    .setSubject(userId)
    .setIssuer(JWT_ISSUER)
    .setAudience(JWT_AUDIENCE)
    .setIssuedAt()
    .setExpirationTime(ACCESS_TOKEN_TTL)
    .sign(secret);
}

export async function verifyAccessToken(token: string): Promise<{ userId: string }> {
  const secret = getJwtSecretBytes();
  const { payload } = await jwtVerify(token, secret, {
    issuer: JWT_ISSUER,
    audience: JWT_AUDIENCE,
  });

  if (!payload.sub || typeof payload.sub !== 'string') {
    throw new Error('Invalid token subject');
  }

  return { userId: payload.sub };
}

/**
 * Hono middleware that enforces a valid Bearer JWT Access Token
 * and injects `userId` into the request context.
 */
export const requireAuth: MiddlewareHandler<AppEnv> = async (c: Context<AppEnv>, next) => {
  const authHeader = c.req.header('Authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return c.json(
      {
        error: 'Unauthorized',
        message: 'Missing or malformed Authorization Bearer token',
      },
      401
    );
  }

  const token = authHeader.slice('Bearer '.length).trim();
  if (!token) {
    return c.json(
      {
        error: 'Unauthorized',
        message: 'Empty Bearer token',
      },
      401
    );
  }

  try {
    const { userId } = await verifyAccessToken(token);
    c.set('userId', userId);
    await next();
  } catch (err) {
    const isConfigError =
      err instanceof Error && err.message.startsWith('JWT_SECRET environment variable');
    if (isConfigError) {
      console.error('[auth] Configuration error:', err.message);
      return c.json(
        {
          error: 'InternalServerError',
          message: 'Authentication service is misconfigured',
        },
        500
      );
    }

    return c.json(
      {
        error: 'Unauthorized',
        message: 'Invalid or expired access token',
      },
      401
    );
  }
};
