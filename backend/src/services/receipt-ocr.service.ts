import type { ParsedReceiptItem, ParseReceiptResponse } from '../validators/ocr.validator.js';
import { AppError } from './errors.js';

export const DEFAULT_GEMINI_MODEL = 'gemini-3.8-flash';
export const FALLBACK_GEMINI_MODEL = 'gemini-3.1-flash-lite';
const GEMINI_API_BASE = 'https://generativelanguage.googleapis.com/v1beta/models';
const MAX_SAFE_IDR = 9_000_000_000_000_000;
const GEMINI_REQUEST_TIMEOUT_MS = 6_000;

const RECEIPT_SYSTEM_PROMPT = `Kamu adalah parser struk belanja, layanan pesan-antar makanan, dan bukti pembayaran Indonesia.
Tugasmu mengekstrak data JSON terstruktur yang sangat akurat dari gambar struk atau bukti transfer.

ATURAN WAJIB:
1. NOMINAL RUPIAH INTEGER:
   - Semua nominal wajib bilangan bulat integer Rupiah (>= 0) tanpa desimal atau tanda koma.
   - Buang desimal sen ",00" atau ".00" di belakang nominal (contoh: "Rp 41.000,00" -> 41000, "Rp24.000.00" -> 24000).
   - Untuk totalAmountIdr, ambil NOMINAL BAYAR AKHIR SESUNGGUHNYA yang dibayar pengguna ("TOTAL HARUS DIBAYAR", "GRAND TOTAL", "Paid", "Total Bayar", "Total Pembayaran", "Pembayaran Berhasil").
   - ABAIKAN "TOTAL SUM" sebelum pembulatan/diskon, "SUBTOTAL", uang tunai yang diserahkan ("CASH", "TUNAI", "JUMLAH" seperti 100.000), "KEMBALIAN"/"CHANGE", dan harga yang DICORET (strikethrough).

2. RINCIAN BARANG (items):
   - Masukkan HANYA barang atau menu nyata dengan HARGA ASLI SESUAI YANG TERTULIS DI STRUK (contoh: "2x Ayam Bakar Kalasan/Potong = 48000" -> quantity: 2, unitPriceIdr: 24000, subtotalIdr: 48000; "1x Terong goreng /1pcs = 8000" -> quantity: 1, unitPriceIdr: 8000, subtotalIdr: 8000).
   - DILARANG memotong, mendiskon, atau menskalakan harga tiap barang dengan voucher atau promo.
   - DILARANG memasukkan "Paid", "Lunas", "Subtotal", "Total Sum", "Grand Total", "Voucher Diskon", "Diskon", "Potongan", "Biaya Pengiriman", "Ongkir", "Biaya Layanan", "Biaya Admin", "Pajak", "PPN", "PB1", "Cash", "Tunai", atau "Kembalian" sebagai item.
   - Untuk bukti transfer bank, m-banking, atau QRIS tanpa rincian barang, kembalikan items sebagai array kosong [].

3. TANGGAL & KATEGORI:
   - Ekstrak transactionDate dalam format "YYYY-MM-DD" jika terlihat jelas pada struk; jika tidak terlihat, kembalikan null.
   - Untuk suggestedCategoryName, pilih TEPAT satu nama yang paling sesuai dari daftar categories yang diberikan; jika tidak ada yang cocok atau daftar kosong, kembalikan null.`;

const NON_ITEM_EXACT_NAMES = new Set([
  'paid',
  'lunas',
  'subtotal',
  'sub total',
  'sub-total',
  'total sum',
  'total',
  'grand total',
  'total bayar',
  'total pembayaran',
  'total harus dibayar',
  'total tagihan',
  'jumlah dibayar',
  'net total',
  'nett total',
  'voucher',
  'voucher diskon',
  'diskon',
  'discount',
  'potongan',
  'hemat',
  'biaya pengiriman',
  'ongkos kirim',
  'pengiriman',
  'ongkir',
  'biaya layanan',
  'service fee',
  'service charge',
  'biaya admin',
  'admin fee',
  'biaya transaksi',
  'pajak',
  'ppn',
  'pb1',
  'tax',
  'cash',
  'tunai',
  'jumlah',
  'kembalian',
  'kembali',
  'change',
]);

const NON_ITEM_PHRASE_INCLUDES = [
  'voucher diskon',
  'total harus dibayar',
  'grand total',
  'total sum',
  'biaya pengiriman',
  'ongkos kirim',
  'biaya layanan',
  'biaya admin',
  'biaya transaksi',
  'kembalian',
  'sudah termasuk pajak',
];

function sanitizeNonNegativeInt(value: unknown): number {
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) return 0;
    return Math.min(MAX_SAFE_IDR, Math.max(0, Math.round(value)));
  }

  if (typeof value === 'string') {
    const cleaned = value
      .trim()
      .replace(/,-$/g, '')
      .replace(/[.,]00$/g, '')
      .replace(/[^\d]/g, '');
    if (!cleaned) return 0;
    const parsed = Number.parseInt(cleaned, 10);
    if (!Number.isFinite(parsed)) return 0;
    return Math.min(MAX_SAFE_IDR, Math.max(0, parsed));
  }

  return 0;
}

function isForbiddenNonItemName(rawName: string): boolean {
  const normalized = rawName
    .toLowerCase()
    .replace(/[:\-–—]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

  if (!normalized) return true;
  if (NON_ITEM_EXACT_NAMES.has(normalized)) return true;

  for (const phrase of NON_ITEM_PHRASE_INCLUDES) {
    if (normalized.includes(phrase)) return true;
  }

  return false;
}

function sanitizeTransactionDate(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  const match = /^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/.exec(trimmed);
  if (!match) return null;

  const year = Number.parseInt(match[1], 10);
  const month = Number.parseInt(match[2], 10);
  const day = Number.parseInt(match[3], 10);
  if (year < 2000 || year > 2100) return null;

  const utcDate = new Date(Date.UTC(year, month - 1, day));
  if (
    utcDate.getUTCFullYear() !== year ||
    utcDate.getUTCMonth() !== month - 1 ||
    utcDate.getUTCDate() !== day
  ) {
    return null;
  }

  return trimmed;
}

function matchAllowedCategory(raw: unknown, allowedCategories?: string[]): string | null {
  if (typeof raw !== 'string' || !allowedCategories || allowedCategories.length === 0) {
    return null;
  }
  const normalizedTarget = raw.trim().toLowerCase();
  if (!normalizedTarget) return null;

  const exact = allowedCategories.find((cat) => cat.trim().toLowerCase() === normalizedTarget);
  return exact ? exact.trim() : null;
}

/**
 * Deterministic integer sanity check on raw AI JSON output:
 * - Normalizes all Rupiah values to non-negative integers (`BIGINT` safe).
 * - Filters out non-item summary/fee/discount/tender rows.
 * - Preserves original printed item prices and auto-fills `subtotalIdr` from `quantity * unitPriceIdr` when missing.
 * - Computes `itemsSubtotalIdr` and `adjustmentIdr`.
 */
export function sanitizeParsedReceipt(
  raw: unknown,
  allowedCategories?: string[]
): ParseReceiptResponse {
  const obj = raw && typeof raw === 'object' ? (raw as Record<string, unknown>) : {};
  const totalAmountIdr = sanitizeNonNegativeInt(obj.totalAmountIdr);
  const transactionDate = sanitizeTransactionDate(obj.transactionDate);
  const suggestedCategoryName = matchAllowedCategory(obj.suggestedCategoryName, allowedCategories);

  const rawItems = Array.isArray(obj.items) ? obj.items : [];
  const items: ParsedReceiptItem[] = [];

  for (const entry of rawItems) {
    if (!entry || typeof entry !== 'object') continue;
    const itemObj = entry as Record<string, unknown>;
    const rawName = typeof itemObj.name === 'string' ? itemObj.name.replace(/\s+/g, ' ').trim() : '';
    if (!rawName || isForbiddenNonItemName(rawName)) continue;

    const rawQty = sanitizeNonNegativeInt(itemObj.quantity);
    const quantity = Math.min(9999, Math.max(1, rawQty || 1));
    let unitPriceIdr = sanitizeNonNegativeInt(itemObj.unitPriceIdr);
    let subtotalIdr = sanitizeNonNegativeInt(itemObj.subtotalIdr);

    if (subtotalIdr === 0 && quantity * unitPriceIdr > 0) {
      subtotalIdr = Math.min(MAX_SAFE_IDR, quantity * unitPriceIdr);
    } else if (unitPriceIdr === 0 && subtotalIdr > 0) {
      unitPriceIdr = Math.floor(subtotalIdr / quantity);
    }

    if (subtotalIdr <= 0) continue;

    items.push({
      name: rawName.slice(0, 160),
      quantity,
      unitPriceIdr,
      subtotalIdr,
    });
  }

  const itemsSubtotalIdr = items.reduce((sum, item) => sum + item.subtotalIdr, 0);
  const adjustmentIdr = items.length > 0 ? totalAmountIdr - itemsSubtotalIdr : 0;

  return {
    totalAmountIdr,
    itemsSubtotalIdr,
    adjustmentIdr,
    transactionDate,
    suggestedCategoryName,
    items,
    parserSource: 'ai',
  };
}

interface GeminiGenerateContentResponse {
  candidates?: Array<{
    content?: {
      parts?: Array<{
        text?: string;
      }>;
    };
  }>;
}

function buildGeminiRequestBody(input: {
  imageBase64: string;
  mimeType: string;
  categories?: string[];
}) {
  const categoryList = input.categories?.map((c) => c.trim()).filter(Boolean) ?? [];
  const userText =
    categoryList.length > 0
      ? `Ekstrak struk ini menjadi JSON. Daftar kategori tersedia: ${categoryList.join(', ')}.`
      : 'Ekstrak struk ini menjadi JSON. Tidak ada daftar kategori tersedia, set suggestedCategoryName ke null.';

  return {
    systemInstruction: {
      parts: [{ text: RECEIPT_SYSTEM_PROMPT }],
    },
    contents: [
      {
        role: 'user',
        parts: [
          { text: userText },
          {
            inlineData: {
              mimeType: input.mimeType,
              data: input.imageBase64,
            },
          },
        ],
      },
    ],
    generationConfig: {
      temperature: 0,
      responseMimeType: 'application/json',
      responseSchema: {
        type: 'OBJECT',
        properties: {
          totalAmountIdr: { type: 'INTEGER' },
          transactionDate: { type: 'STRING', nullable: true },
          suggestedCategoryName: { type: 'STRING', nullable: true },
          items: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              properties: {
                name: { type: 'STRING' },
                quantity: { type: 'INTEGER' },
                unitPriceIdr: { type: 'INTEGER' },
                subtotalIdr: { type: 'INTEGER' },
              },
              required: ['name', 'quantity', 'unitPriceIdr', 'subtotalIdr'],
            },
          },
        },
        required: ['totalAmountIdr', 'transactionDate', 'suggestedCategoryName', 'items'],
      },
    },
  };
}

function extractGeminiJsonPayload(rawBody: GeminiGenerateContentResponse): unknown {
  const text = rawBody.candidates?.[0]?.content?.parts?.[0]?.text;
  if (!text || typeof text !== 'string') {
    throw new Error('Empty Gemini candidate payload');
  }

  const trimmed = text
    .trim()
    .replace(/^```json\s*/i, '')
    .replace(/^```\s*/i, '')
    .replace(/\s*```$/i, '')
    .trim();

  return JSON.parse(trimmed);
}

export interface ParseReceiptDeps {
  apiKey?: string;
  model?: string;
  fetchFn?: typeof fetch;
}

async function callGeminiModel(
  model: string,
  apiKey: string,
  body: ReturnType<typeof buildGeminiRequestBody>,
  fetchFn: typeof fetch
): Promise<Response> {
  const url = `${GEMINI_API_BASE}/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
  return fetchFn(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(GEMINI_REQUEST_TIMEOUT_MS),
  });
}

export async function parseReceiptWithGemini(
  input: {
    imageBase64: string;
    mimeType: string;
    categories?: string[];
  },
  deps?: ParseReceiptDeps
): Promise<ParseReceiptResponse> {
  const apiKey = (deps?.apiKey ?? process.env.GEMINI_API_KEY)?.trim();
  if (!apiKey) {
    throw new AppError(
      503,
      'AiOcrNotConfigured',
      'Layanan AI pembaca struk belum dikonfigurasi pada server.'
    );
  }

  const primaryModel =
    (deps?.model ?? process.env.GEMINI_MODEL)?.trim() || DEFAULT_GEMINI_MODEL;
  const fetchFn = deps?.fetchFn ?? fetch;
  const requestBody = buildGeminiRequestBody(input);

  let response: Response;
  try {
    response = await callGeminiModel(primaryModel, apiKey, requestBody, fetchFn);
    if (
      (response.status === 429 || response.status === 404) &&
      primaryModel !== FALLBACK_GEMINI_MODEL
    ) {
      response = await callGeminiModel(FALLBACK_GEMINI_MODEL, apiKey, requestBody, fetchFn);
    }
  } catch {
    throw new AppError(
      503,
      'AiOcrUnavailable',
      'Layanan AI pembaca struk tidak merespons tepat waktu. Silakan gunakan pembacaan lokal.'
    );
  }

  if (!response.ok) {
    throw new AppError(
      503,
      'AiOcrUnavailable',
      `Layanan AI pembaca struk sedang tidak tersedia (${response.status}). Silakan gunakan pembacaan lokal.`
    );
  }

  try {
    const rawResponse = (await response.json()) as GeminiGenerateContentResponse;
    const parsedJson = extractGeminiJsonPayload(rawResponse);
    return sanitizeParsedReceipt(parsedJson, input.categories);
  } catch {
    throw new AppError(
      503,
      'AiOcrInvalidOutput',
      'Respons AI pembaca struk tidak dapat diproses. Silakan gunakan pembacaan lokal.'
    );
  }
}
