import type { MiddlewareHandler } from 'hono';
import type { AppEnv } from './auth.js';

interface RateLimitBucket {
  count: number;
  resetAt: number;
}

export interface RateLimiterOptions {
  windowMs: number;
  maxRequests: number;
  keyPrefix: string;
}

function getClientIdentifier(c: Parameters<MiddlewareHandler<AppEnv>>[0]): string {
  const userId = c.get('userId');
  if (userId) {
    return `user:${userId}`;
  }

  const forwardedFor = c.req.header('x-forwarded-for');
  if (forwardedFor) {
    const firstIp = forwardedFor.split(',')[0]?.trim();
    if (firstIp) return `ip:${firstIp}`;
  }

  const realIp = c.req.header('x-real-ip')?.trim();
  if (realIp) {
    return `ip:${realIp}`;
  }

  return 'ip:unknown';
}

/**
 * In-memory fixed-window rate limiter middleware for sensitive endpoints
 * such as `/api/v1/auth/*` and `/api/v1/groups/join`.
 */
export function createRateLimiter(options: RateLimiterOptions): MiddlewareHandler<AppEnv> {
  const buckets = new Map<string, RateLimitBucket>();

  return async (c, next) => {
    const now = Date.now();

    // Opportunistic cleanup to keep bucket map bounded
    if (buckets.size > 1000) {
      for (const [k, bucket] of buckets.entries()) {
        if (bucket.resetAt <= now) {
          buckets.delete(k);
        }
      }
    }

    const key = `${options.keyPrefix}:${getClientIdentifier(c)}`;
    const existing = buckets.get(key);

    if (!existing || existing.resetAt <= now) {
      const resetAt = now + options.windowMs;
      buckets.set(key, { count: 1, resetAt });
      c.header('X-RateLimit-Limit', String(options.maxRequests));
      c.header('X-RateLimit-Remaining', String(Math.max(0, options.maxRequests - 1)));
      c.header('X-RateLimit-Reset', String(Math.ceil(resetAt / 1000)));
      await next();
      return;
    }

    if (existing.count >= options.maxRequests) {
      const retryAfterSec = Math.max(1, Math.ceil((existing.resetAt - now) / 1000));
      c.header('Retry-After', String(retryAfterSec));
      c.header('X-RateLimit-Limit', String(options.maxRequests));
      c.header('X-RateLimit-Remaining', '0');
      c.header('X-RateLimit-Reset', String(Math.ceil(existing.resetAt / 1000)));
      return c.json(
        {
          error: 'TooManyRequests',
          message: `Terlalu banyak permintaan. Coba lagi dalam ${retryAfterSec} detik.`,
        },
        429
      );
    }

    existing.count += 1;
    c.header('X-RateLimit-Limit', String(options.maxRequests));
    c.header('X-RateLimit-Remaining', String(Math.max(0, options.maxRequests - existing.count)));
    c.header('X-RateLimit-Reset', String(Math.ceil(existing.resetAt / 1000)));
    await next();
  };
}

export const authRateLimiter = createRateLimiter({
  keyPrefix: 'auth',
  windowMs: 15 * 60 * 1000,
  maxRequests: 20,
});

export const groupJoinRateLimiter = createRateLimiter({
  keyPrefix: 'group-join',
  windowMs: 15 * 60 * 1000,
  maxRequests: 15,
});
