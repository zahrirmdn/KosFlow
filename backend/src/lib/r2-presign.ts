import crypto from 'node:crypto';
import { AppError } from '../services/errors.js';

export interface R2Config {
  accountId: string;
  accessKeyId: string;
  secretAccessKey: string;
  bucketName: string;
  publicBaseUrl?: string;
}

export function loadR2ConfigFromEnv(): R2Config | null {
  const accountId = process.env.R2_ACCOUNT_ID?.trim();
  const accessKeyId = process.env.R2_ACCESS_KEY_ID?.trim();
  const secretAccessKey = process.env.R2_SECRET_ACCESS_KEY?.trim();
  const bucketName = process.env.R2_BUCKET_NAME?.trim();

  if (!accountId || !accessKeyId || !secretAccessKey || !bucketName) {
    return null;
  }

  return {
    accountId,
    accessKeyId,
    secretAccessKey,
    bucketName,
    publicBaseUrl: process.env.R2_PUBLIC_BASE_URL?.trim() || undefined,
  };
}

function sha256Hex(data: string): string {
  return crypto.createHash('sha256').update(data, 'utf8').digest('hex');
}

function hmacSha256(key: Buffer | string, data: string): Buffer {
  return crypto.createHmac('sha256', key).update(data, 'utf8').digest();
}

function encodeRfc3986Path(path: string): string {
  return path
    .split('/')
    .map((segment) => encodeURIComponent(segment).replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`))
    .join('/');
}

export function createR2PresignedPutUrl(input: {
  config: R2Config;
  objectKey: string;
  contentType: string;
  expiresInSeconds?: number;
  now?: Date;
}): {
  uploadUrl: string;
  objectKey: string;
  publicUrl: string | null;
  expiresInSeconds: number;
} {
  const expiresInSeconds = Math.min(Math.max(input.expiresInSeconds ?? 300, 60), 900);
  const now = input.now ?? new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);
  const region = 'auto';
  const service = 's3';
  const host = `${input.config.accountId}.r2.cloudflarestorage.com`;
  const canonicalUri = `/${encodeRfc3986Path(input.config.bucketName)}/${encodeRfc3986Path(input.objectKey)}`;
  const credentialScope = `${dateStamp}/${region}/${service}/aws4_request`;

  const queryParams = new URLSearchParams({
    'X-Amz-Algorithm': 'AWS4-HMAC-SHA256',
    'X-Amz-Credential': `${input.config.accessKeyId}/${credentialScope}`,
    'X-Amz-Date': amzDate,
    'X-Amz-Expires': String(expiresInSeconds),
    'X-Amz-SignedHeaders': 'content-type;host',
  });

  // Sort query parameters strictly by key name for AWS SigV4 canonical query string
  const sortedEntries = Array.from(queryParams.entries()).sort(([a], [b]) =>
    a < b ? -1 : a > b ? 1 : 0
  );
  const canonicalQuery = sortedEntries
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(v)}`)
    .join('&');

  const canonicalHeaders = `content-type:${input.contentType}\nhost:${host}\n`;
  const signedHeaders = 'content-type;host';
  const canonicalRequest = [
    'PUT',
    canonicalUri,
    canonicalQuery,
    canonicalHeaders,
    signedHeaders,
    'UNSIGNED-PAYLOAD',
  ].join('\n');

  const stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    credentialScope,
    sha256Hex(canonicalRequest),
  ].join('\n');

  const kDate = hmacSha256(`AWS4${input.config.secretAccessKey}`, dateStamp);
  const kRegion = hmacSha256(kDate, region);
  const kService = hmacSha256(kRegion, service);
  const kSigning = hmacSha256(kService, 'aws4_request');
  const signature = hmacSha256(kSigning, stringToSign).toString('hex');

  const uploadUrl = `https://${host}${canonicalUri}?${canonicalQuery}&X-Amz-Signature=${signature}`;
  const publicUrl = input.config.publicBaseUrl
    ? `${input.config.publicBaseUrl.replace(/\/+$/, '')}/${input.objectKey}`
    : null;

  return {
    uploadUrl,
    objectKey: input.objectKey,
    publicUrl,
    expiresInSeconds,
  };
}

export function generatePresignedReceiptUpload(input: {
  userId: string;
  contentType: string;
  sizeBytes: number;
  filename?: string;
}): {
  uploadUrl: string;
  objectKey: string;
  publicUrl: string | null;
  expiresInSeconds: number;
} {
  const config = loadR2ConfigFromEnv();
  if (!config) {
    throw new AppError(
      503,
      'StorageNotConfigured',
      'Penyimpanan bukti foto (Cloudflare R2) belum dikonfigurasi di server.'
    );
  }

  const ext =
    input.contentType === 'image/png'
      ? 'png'
      : input.contentType === 'image/webp'
        ? 'webp'
        : 'jpg';
  const objectKey = `receipts/${input.userId}/${Date.now()}-${crypto.randomUUID()}.${ext}`;

  return createR2PresignedPutUrl({
    config,
    objectKey,
    contentType: input.contentType,
  });
}
