export interface CompressedReceiptImage {
  imageBase64: string;
  mimeType: 'image/jpeg';
  previewDataUrl: string;
  byteLength: number;
  width: number;
  height: number;
}

const MAX_LONGEST_EDGE = 1400;
const FALLBACK_LONGEST_EDGE = 1080;
const TARGET_MAX_BYTES = 350 * 1024; // 350 KB
const QUALITY_STEPS = [0.82, 0.72, 0.6, 0.48, 0.36];

function loadImageElement(file: File): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const objectUrl = URL.createObjectURL(file);
    const img = new Image();
    img.onload = () => {
      URL.revokeObjectURL(objectUrl);
      resolve(img);
    };
    img.onerror = () => {
      URL.revokeObjectURL(objectUrl);
      reject(new Error('Gagal membaca file gambar struk.'));
    };
    img.src = objectUrl;
  });
}

function estimateBase64Bytes(base64: string): number {
  const padding = base64.endsWith('==') ? 2 : base64.endsWith('=') ? 1 : 0;
  return Math.floor((base64.length * 3) / 4) - padding;
}

function renderScaledCanvas(
  source: HTMLImageElement,
  maxEdge: number
): { canvas: HTMLCanvasElement; width: number; height: number } {
  const naturalWidth = source.naturalWidth || source.width;
  const naturalHeight = source.naturalHeight || source.height;
  if (!naturalWidth || !naturalHeight) {
    throw new Error('Dimensi gambar tidak valid.');
  }

  const longest = Math.max(naturalWidth, naturalHeight);
  const scale = longest > maxEdge ? maxEdge / longest : 1;
  const width = Math.max(1, Math.round(naturalWidth * scale));
  const height = Math.max(1, Math.round(naturalHeight * scale));

  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;

  const ctx = canvas.getContext('2d');
  if (!ctx) {
    throw new Error('Perangkat tidak mendukung pemrosesan gambar canvas.');
  }
  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, width, height);
  ctx.drawImage(source, 0, 0, width, height);

  return { canvas, width, height };
}

export async function compressReceiptImage(file: File): Promise<CompressedReceiptImage> {
  if (!file.type.startsWith('image/')) {
    throw new Error('Pilih file gambar struk (JPEG, PNG, atau WebP).');
  }

  const img = await loadImageElement(file);
  const edgeTargets = [MAX_LONGEST_EDGE, FALLBACK_LONGEST_EDGE];

  let bestResult: CompressedReceiptImage | null = null;

  for (const maxEdge of edgeTargets) {
    const { canvas, width, height } = renderScaledCanvas(img, maxEdge);

    for (const quality of QUALITY_STEPS) {
      const dataUrl = canvas.toDataURL('image/jpeg', quality);
      const commaIdx = dataUrl.indexOf(',');
      if (commaIdx === -1) continue;
      const base64 = dataUrl.slice(commaIdx + 1);
      const byteLength = estimateBase64Bytes(base64);

      bestResult = {
        imageBase64: base64,
        mimeType: 'image/jpeg',
        previewDataUrl: dataUrl,
        byteLength,
        width,
        height,
      };

      if (byteLength <= TARGET_MAX_BYTES) {
        return bestResult;
      }
    }
  }

  if (!bestResult) {
    throw new Error('Gagal mengompres gambar struk.');
  }

  return bestResult;
}

const AVATAR_MAX_DIM = 256;
const AVATAR_MAX_BYTES = 98 * 1024; // <= 100 KB binary (~131k base64 chars, < 160k backend limit)
const AVATAR_QUALITY_STEPS = [0.85, 0.72, 0.58, 0.45, 0.34];

/**
 * Compresses an avatar photo to <= 256x256 JPEG data URL under 100 KB
 * matching PATCH /api/v1/auth/me contract.
 */
export async function compressAvatarDataUrl(file: File): Promise<string> {
  if (!file.type.startsWith('image/')) {
    throw new Error('Pilih file gambar (JPEG, PNG, atau WebP).');
  }

  const img = await loadImageElement(file);
  const { canvas } = renderScaledCanvas(img, AVATAR_MAX_DIM);

  let bestDataUrl: string | null = null;
  for (const quality of AVATAR_QUALITY_STEPS) {
    const dataUrl = canvas.toDataURL('image/jpeg', quality);
    const commaIdx = dataUrl.indexOf(',');
    if (commaIdx === -1) continue;
    const byteLength = estimateBase64Bytes(dataUrl.slice(commaIdx + 1));
    bestDataUrl = dataUrl;
    if (byteLength <= AVATAR_MAX_BYTES && dataUrl.length <= 155_000) {
      return dataUrl;
    }
  }

  if (!bestDataUrl || bestDataUrl.length > 155_000) {
    throw new Error('Ukuran foto terlalu besar setelah dikompres. Pilih foto lain.');
  }

  return bestDataUrl;
}
