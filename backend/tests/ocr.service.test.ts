import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { OpenAPIHono } from '@hono/zod-openapi';
import { signAccessToken, type AppEnv } from '../src/middleware/auth.js';
import { ocrRoutes } from '../src/routes/ocr.routes.js';
import { AppError } from '../src/services/errors.js';
import {
  DEFAULT_GEMINI_MODEL,
  FALLBACK_GEMINI_MODEL,
  parseReceiptWithGemini,
  sanitizeParsedReceipt,
} from '../src/services/receipt-ocr.service.js';
import {
  MAX_OCR_IMAGE_BASE64_LENGTH,
  ParseReceiptRequestSchema,
} from '../src/validators/ocr.validator.js';

function createTestOcrApp() {
  const app = new OpenAPIHono<AppEnv>();
  app.onError((err, c) => {
    if (err instanceof AppError) {
      return c.json({ error: err.code, message: err.message }, err.statusCode);
    }
    return c.json({ error: 'InternalServerError', message: 'Internal error' }, 500);
  });
  app.route('/api/v1/ocr', ocrRoutes);
  return app;
}

describe('AI Receipt Parser — Deterministic Sanity Check & Graceful 503', () => {
  it('mempertahankan harga asli item struk ShopeeFood, menghitung adjustmentIdr negatif, dan menyaring baris non-barang', () => {
    const result = sanitizeParsedReceipt(
      {
        totalAmountIdr: 41_000,
        transactionDate: '2026-12-09',
        suggestedCategoryName: 'makan & minum',
        items: [
          {
            name: 'Ayam Bakar Kalasan/Potong',
            quantity: 2,
            unitPriceIdr: 24_000,
            subtotalIdr: 0, // Harus diisi otomatis dari quantity * unitPriceIdr
          },
          {
            name: 'Terong goreng /1pcs',
            quantity: 1,
            unitPriceIdr: 8_000,
            subtotalIdr: 8_000,
          },
          { name: 'Subtotal', quantity: 1, unitPriceIdr: 56_000, subtotalIdr: 56_000 },
          { name: 'Voucher Diskon', quantity: 1, unitPriceIdr: 20_000, subtotalIdr: 20_000 },
          { name: 'Biaya Pengiriman', quantity: 1, unitPriceIdr: 3_000, subtotalIdr: 3_000 },
          { name: 'Biaya Layanan', quantity: 1, unitPriceIdr: 2_000, subtotalIdr: 2_000 },
          { name: 'Paid', quantity: 1, unitPriceIdr: 41_000, subtotalIdr: 41_000 },
          { name: 'Kembalian', quantity: 1, unitPriceIdr: 9_000, subtotalIdr: 9_000 },
        ],
      },
      ['Makan & Minum', 'Transportasi', 'Belanja']
    );

    assert.equal(result.totalAmountIdr, 41_000);
    assert.equal(result.itemsSubtotalIdr, 56_000);
    assert.equal(result.adjustmentIdr, -15_000);
    assert.equal(result.transactionDate, '2026-12-09');
    assert.equal(result.suggestedCategoryName, 'Makan & Minum');
    assert.equal(result.parserSource, 'ai');
    assert.equal(result.items.length, 2);
    assert.deepEqual(result.items[0], {
      name: 'Ayam Bakar Kalasan/Potong',
      quantity: 2,
      unitPriceIdr: 24_000,
      subtotalIdr: 48_000,
    });
    assert.deepEqual(result.items[1], {
      name: 'Terong goreng /1pcs',
      quantity: 1,
      unitPriceIdr: 8_000,
      subtotalIdr: 8_000,
    });
  });

  it('membuang desimal sen, menolak tanggal kalender invalid, dan mengembalikan items kosong untuk QRIS/transfer', () => {
    const result = sanitizeParsedReceipt(
      {
        totalAmountIdr: 'Rp 75.000,00',
        transactionDate: '2026-02-30',
        suggestedCategoryName: 'Kategori Fiktif',
        items: [],
      },
      ['Makan & Minum', 'Belanja']
    );

    assert.equal(result.totalAmountIdr, 75_000);
    assert.equal(result.itemsSubtotalIdr, 0);
    assert.equal(result.adjustmentIdr, 0);
    assert.equal(result.transactionDate, null);
    assert.equal(result.suggestedCategoryName, null);
    assert.deepEqual(result.items, []);
  });

  it('menolak payload base64 melebihi 700.000 karakter', () => {
    const oversized = ParseReceiptRequestSchema.safeParse({
      imageBase64: 'A'.repeat(MAX_OCR_IMAGE_BASE64_LENGTH + 1),
      mimeType: 'image/jpeg',
    });
    assert.equal(oversized.success, false);
  });

  it('mengembalikan 503 terstruktur saat GEMINI_API_KEY tidak tersedia', async () => {
    const prevKey = process.env.GEMINI_API_KEY;
    const prevJwt = process.env.JWT_SECRET;
    delete process.env.GEMINI_API_KEY;
    process.env.JWT_SECRET = 'test-jwt-secret-key-minimum-16';

    try {
      await assert.rejects(
        () =>
          parseReceiptWithGemini(
            { imageBase64: 'dGVzdA==', mimeType: 'image/jpeg' },
            { apiKey: '' }
          ),
        (err: unknown) => {
          assert.ok(err instanceof AppError);
          assert.equal(err.statusCode, 503);
          assert.equal(err.code, 'AiOcrNotConfigured');
          return true;
        }
      );

      const app = createTestOcrApp();
      const token = await signAccessToken('11111111-1111-4111-8111-111111111111');
      const res = await app.request('/api/v1/ocr/parse-receipt', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          imageBase64: 'dGVzdA==',
          mimeType: 'image/jpeg',
          categories: ['Makan & Minum'],
        }),
      });

      assert.equal(res.status, 503);
      const body = (await res.json()) as { error: string; message: string };
      assert.equal(body.error, 'AiOcrNotConfigured');
      assert.ok(body.message.length > 0);
    } finally {
      if (prevKey !== undefined) process.env.GEMINI_API_KEY = prevKey;
      else delete process.env.GEMINI_API_KEY;
      if (prevJwt !== undefined) process.env.JWT_SECRET = prevJwt;
      else delete process.env.JWT_SECRET;
    }
  });

  it('mencoba fallback model sekali saat primary 429 dan mengembalikan 503 jika fallback juga 429', async () => {
    const calledModels: string[] = [];
    const mockFetch: typeof fetch = async (input) => {
      const url = String(input);
      if (url.includes(DEFAULT_GEMINI_MODEL)) {
        calledModels.push(DEFAULT_GEMINI_MODEL);
        return new Response(JSON.stringify({ error: { code: 429 } }), { status: 429 });
      }
      if (url.includes(FALLBACK_GEMINI_MODEL)) {
        calledModels.push(FALLBACK_GEMINI_MODEL);
        return new Response(
          JSON.stringify({
            candidates: [
              {
                content: {
                  parts: [
                    {
                      text: JSON.stringify({
                        totalAmountIdr: 25000,
                        transactionDate: '2026-12-10',
                        suggestedCategoryName: 'Makan & Minum',
                        items: [
                          {
                            name: 'Kopi Susu',
                            quantity: 1,
                            unitPriceIdr: 25000,
                            subtotalIdr: 25000,
                          },
                        ],
                      }),
                    },
                  ],
                },
              },
            ],
          }),
          { status: 200, headers: { 'Content-Type': 'application/json' } }
        );
      }
      return new Response('Not Found', { status: 404 });
    };

    const recovered = await parseReceiptWithGemini(
      {
        imageBase64: 'dGVzdA==',
        mimeType: 'image/jpeg',
        categories: ['Makan & Minum'],
      },
      { apiKey: 'fake-key', fetchFn: mockFetch }
    );

    assert.deepEqual(calledModels, [DEFAULT_GEMINI_MODEL, FALLBACK_GEMINI_MODEL]);
    assert.equal(recovered.totalAmountIdr, 25_000);
    assert.equal(recovered.items.length, 1);

    const always429Fetch: typeof fetch = async () =>
      new Response(JSON.stringify({ error: { code: 429 } }), { status: 429 });

    await assert.rejects(
      () =>
        parseReceiptWithGemini(
          { imageBase64: 'dGVzdA==', mimeType: 'image/jpeg' },
          { apiKey: 'fake-key', fetchFn: always429Fetch }
        ),
      (err: unknown) => {
        assert.ok(err instanceof AppError);
        assert.equal(err.statusCode, 503);
        assert.equal(err.code, 'AiOcrUnavailable');
        return true;
      }
    );
  });
});
