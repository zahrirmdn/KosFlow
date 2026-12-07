# KosFlow

Aplikasi iOS native pengelola keuangan pribadi dengan fitur patungan / talangan kos multi-user, penyederhanaan utang (Debt Simplification), serta integrasi Apple Shortcuts & Apple Vision OCR.

## Dokumen Acuan Utama

Sebelum mengubah atau menambah fitur, baca spesifikasi dan aturan teknis berikut:

- **Spesifikasi Kebutuhan (`SRS/`):** [SRS - Aplikasi Keuangan Pribadi & Patungan Kos (iOS).pdf](SRS/SRS%20-%20Aplikasi%20Keuangan%20Pribadi%20%26%20Patungan%20Kos%20%28iOS%29.pdf)
- **Panduan Teknis & Aturan AI Agent (`docs/`):**
  1. [docs/01-architecture.md](docs/01-architecture.md) — Peta arsitektur end-to-end, penanganan cold start Neon, dan isolasi privasi data.
  2. [docs/02-accounting-rules.md](docs/02-accounting-rules.md) — Aturan integer IDR (`BIGINT`/`Int64`), logika akuntansi talangan, pembulatan deterministik, dan ACID FIFO settlement.
  3. [docs/03-api-contract.md](docs/03-api-contract.md) — Daftar seluruh endpoint `/api/v1/*`, format error JSON, dan kontrak khusus Apple Shortcuts.
  4. [docs/04-ios-and-shortcuts.md](docs/04-ios-and-shortcuts.md) — Konvensi SwiftUI/MVVM, Shared Keychain Access Group, AppIntents, dan Vision OCR.
  5. [docs/05-agent-checklist.md](docs/05-agent-checklist.md) — Checklist wajib verifikasi keamanan, kontrak API, dan build (`tsc` & Xcode).

## Struktur Monorepo

```text
KosFlow/
├── SRS/            # Dokumen Software Requirements Specification (SRS v1.1)
├── docs/           # Panduan arsitektur, akuntansi, kontrak API, iOS, & checklist agent
├── backend/        # REST API (Hono + TypeScript + Drizzle ORM + Neon PostgreSQL, siap Vercel)
├── ios/            # Aplikasi iOS Native (Swift 6, SwiftUI iOS 17+, MVVM, AppIntents, Vision)
├── .gitignore
└── README.md
```

## Prasyarat

- **Backend:** Node.js 20+, npm, Neon PostgreSQL (`DATABASE_URL`)
- **iOS:** macOS dengan Xcode (iOS 17+ SDK)

## Menjalankan Backend Secara Lokal

```bash
cd backend
cp .env.example .env
# Isi DATABASE_URL dan JWT_SECRET (min. 32 karakter) di .env
npm install
npx drizzle-kit push
npm run db:seed
npm run dev
```

- Healthcheck: `GET http://localhost:3000/health`
- Swagger UI: `GET http://localhost:3000/docs`
- OpenAPI Spec: `GET http://localhost:3000/openapi.json`

## Aturan Teknis Inti

- **Nominal Uang (IDR):** Seluruh nominal uang wajib menggunakan integer (`BIGINT` di PostgreSQL / `Int64` di Swift). Dilarang menggunakan `FLOAT` atau `DOUBLE`.
- **Keamanan Secret:** Jangan menyimpan credential atau secret asli di repositori; gunakan `.env` (gitignored) dan dokumentasikan variabelnya di `.env.example`.
- **Verifikasi Build:** Jalankan `npx tsc --noEmit` untuk setiap perubahan `backend/`, dan verifikasi build Xcode untuk setiap perubahan `ios/`.
