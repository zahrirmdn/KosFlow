# 01 — Arsitektur Sistem KosFlow

Dokumen ini menjadi acuan arsitektur end-to-end KosFlow berdasarkan SRS v1.1 dan implementasi aktual di `backend/` serta `ios/`.

## 1. Peta Arsitektur End-to-End

```text
┌──────────────────────────────────────────────────────────────────────┐
│ iOS Native App (iOS 17+, Swift 6, SwiftUI, MVVM)                     │
│  • Local Cache (SwiftData — target offline read-only)                │
│  • On-Device OCR (Apple Vision — Struk & Bukti Transfer)             │
│  • Keychain (Shared Access Group: com.kosflow.shared)                 │
└───────────────────────────────┬──────────────────────────────────────┘
                                │ HTTPS / JSON + Bearer JWT
                                │ + Idempotency-Key (POST/PATCH)
                                ▼
┌──────────────────────────────────────────────────────────────────────┐
│ Hono REST API (TypeScript + @hono/zod-openapi + Drizzle ORM)         │
│  • Deploy: Vercel Zero-Config Hono (`backend/src/index.ts`)          │
│  • Lokal : `@hono/node-server` (`npm run dev`, port 3000)            │
│  • OpenAPI Spec: `/openapi.json` & Swagger UI: `/docs`               │
└───────────────────────────────┬──────────────────────────────────────┘
                                │ WebSocket Pool (`ws`)
                                │ Interactive ACID `db.transaction`
                                ▼
┌──────────────────────────────────────────────────────────────────────┐
│ Neon Serverless PostgreSQL (v16+, Free Tier)                         │
│  • Driver: `@neondatabase/serverless` `Pool`                         │
│  • Adapter: `drizzle-orm/neon-serverless` (BUKAN `neon-http`)        │
│  • Opsional Storage: Cloudflare R2 (foto struk / bukti <= 500 KB)    │
└──────────────────────────────────────────────────────────────────────┘
```

### Keputusan Koneksi Database (Wajib Dipertahankan)
- File `backend/src/db/index.ts` **wajib** memakai `Pool` dari `@neondatabase/serverless` + `neonConfig.webSocketConstructor = ws` dengan adapter `drizzle-orm/neon-serverless`.
- **Dilarang** mengganti ke `drizzle-orm/neon-http` karena operasi patungan dan pelunasan memerlukan interactive `db.transaction(...)` dengan row-level locking (`.for('update')`).
- Pada deployment Vercel (zero-config Hono), `backend/src/index.ts` mengekspor instance Hono (`export default app;`) dan hanya menjalankan `serve(...)` saat `!process.env.VERCEL`. `backend/vercel.json` menggunakan `"framework": "hono"` tanpa `outputDirectory` atau `rewrites` statis.

## 2. Penanganan Cold Start Neon PostgreSQL

Neon Free Tier menerapkan mekanisme *scale-to-zero* saat database idle sehingga request pertama dapat mengalami jeda cold start (target SRS: selesai `< 3,5 detik`, warm P95 `< 500 ms`).

Aturan wajib di sisi klien iOS (`ios/KosFlow/Core/Network/APIClient.swift`):
- **Timeout minimal 15 detik** (implementasi saat ini: `timeoutIntervalForRequest = 20s`, `timeoutIntervalForResource = 45s`).
- **Retry otomatis dengan backoff** (hingga 3 percobaan) untuk kegagalan transien jaringan (`URLError.timedOut`, `.cannotConnectToHost`, `.networkConnectionLost`, `.cannotFindHost`) dan status HTTP `502`, `503`, `504`.
- **Idempotensi pada retry mutasi:** Setiap request `POST`/`PATCH` menyertakan header `Idempotency-Key` (dan `idempotencyKey` di body `POST /api/v1/transactions`) yang **sama** di seluruh percobaan retry agar tidak pernah terjadi pencatatan atau pemotongan saldo ganda.
- UI harus menampilkan indikator loading yang informatif dan pesan error berbahasa Indonesia yang jelas.

## 3. Aturan Isolasi Privasi Data

Sesuai SRS Bagian 2.5 & 5.3, data keuangan pribadi pengguna **tidak boleh pernah bocor** ke anggota grup kos lain:

| Domain Data | Lingkup Akses | Aturan Penegakan di Server |
| :--- | :--- | :--- |
| `wallets` | Privat (1 pemilik) | Setiap query `SELECT`/`UPDATE` wajib memfilter `wallets.userId = c.get('userId')`. Saldo dan daftar dompet tidak pernah diekspos di endpoint grup. |
| `transactions` (pribadi & transfer) | Privat (1 pemilik) | Hanya dapat dibaca/dibuat oleh `userId` pemilik token. |
| `groups`, `group_members`, `expense_splits`, `settlements` | Anggota Aktif Grup | Wajib memverifikasi keanggotaan aktif (`group_members.userId = userId AND isActive = true`) sebelum membaca saldo grup, mencatat patungan, atau mengajukan pelunasan. |
| `confirmSettlement` | Kreditur Sah | Wajib memverifikasi `toMember.userId === actorUserId` sebelum mengubah status `pending -> confirmed`. |
| Guest Member | Entitas Bayangan Grup | `group_members.userId = NULL` dan `isGuest = true`; tidak memiliki akun login, namun ikut terhitung dalam `expense_splits` dan Debt Simplification. |

## 4. Struktur Modul Monorepo

- `backend/src/db/`: `index.ts` (Neon Pool + Drizzle), `schema.ts` (8 tabel inti), `seed.ts` (kategori default sistem).
- `backend/src/middleware/`: `auth.ts` (JWT Bearer verification), `rate-limit.ts` (proteksi `/auth/*` & `/groups/join`).
- `backend/src/services/`: `expense.service.ts` (logika atomik patungan, pelunasan FIFO, Debt Simplification, soft-leave), `errors.ts`.
- `backend/src/validators/` & `backend/src/routes/`: Kontrak Zod OpenAPI & handler endpoint `/api/v1/*`.
- `backend/vercel.json`: Konfigurasi minimal zero-config Hono (`"framework": "hono"`).
- `ios/KosFlow/`: `App/`, `Core/` (`Security`, `Network`, `OCR`), `Features/` (`Auth`, `Dashboard`, `Wallets`, `Groups`, `Settlements`), `Intents/`.
