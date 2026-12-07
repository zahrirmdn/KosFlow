# 05 — Checklist Wajib AI Agent Sebelum Menyelesaikan Task

Setiap AI agent (atau developer) yang menulis atau mengubah kode di repositori **KosFlow** wajib membaca `docs/01`–`04` serta memeriksa checklist ini sebelum menutup task.

## 1. Keamanan & Rahasia (Secrets)
- [ ] **Dilarang keras** menaruh `DATABASE_URL`, `JWT_SECRET`, password, atau credential asli di kode sumber, dokumentasi, atau log commit.
- [ ] Gunakan `backend/.env` (yang diabaikan oleh root `.gitignore`) dan dokumentasikan nama variabel baru di `backend/.env.example`.
- [ ] Di iOS, token JWT hanya disimpan di `KeychainManager` (Shared Keychain Access Group), **tidak pernah** di `UserDefaults`.

## 2. Integritas Akuntansi & Database
- [ ] Semua nominal Rupiah (IDR) memakai `bigint(..., { mode: 'number' })` di PostgreSQL/Drizzle dan `Int64` di Swift — nol `FLOAT`/`DOUBLE`.
- [ ] Semua operasi saldo multi-baris (`transfer`, `group_split`, `confirmSettlement`, `softLeaveGroup`) berjalan di dalam `db.transaction` dengan `.for('update')`.
- [ ] Koneksi Neon di `backend/src/db/index.ts` tetap memakai `Pool` (`drizzle-orm/neon-serverless`) + `ws`, bukan `neon-http`.
- [ ] Pelunasan (`confirmSettlement`) hanya mengubah saldo dompet dan alokasi FIFO `expense_splits` — **tidak** membuat transaksi `income`/`expense` baru.
- [ ] Soft-leave grup menolak jika `netBalanceIdr !== 0`.
- [ ] Jika menambah/mengubah skema di `backend/src/db/schema.ts`, sinkronkan ke Neon dengan `npx drizzle-kit push` (atau migrasi terversi `npm run db:generate` & `npm run db:migrate`).

## 3. Validasi Input, Otorisasi & Kontrak API
- [ ] Semua body, query, dan path parameter endpoint Hono divalidasi dengan `zod` melalui `@hono/zod-openapi`.
- [ ] Setiap endpoint data pribadi memverifikasi kepemilikan `userId` di server; setiap endpoint grup memverifikasi keanggotaan aktif (`groupId` + `userId` + `isActive = true`).
- [ ] Endpoint sensitif (`/api/v1/auth/*`, `/api/v1/groups/join`) tetap terlindungi oleh rate limiter.
- [ ] Perubahan kontrak JSON di `backend/src/validators/` wajib diselaraskan dengan `ios/KosFlow/Core/Network/APIModels.swift` dan `docs/03-api-contract.md`.
- [ ] Jangan tambahkan dependensi native OS-specific di `backend/package.json` yang dapat gagal di-build pada Vercel Linux Serverless.

## 4. Aturan iOS & Apple Shortcuts
- [ ] `VerifyTransferIntent` tetap memanggil `requestConfirmation(...)` sebelum `confirmSettlement` (human-in-the-loop).
- [ ] Ekstraksi nominal struk dilakukan lokal via `Vision` (`VNRecognizeTextRequest`), bukan layanan AI eksternal.
- [ ] Jika menambah file `.swift` baru di `ios/KosFlow/`, pastikan file tersebut terdaftar di `ios/KosFlow.xcodeproj/project.pbxproj`.

## 5. Verifikasi Wajib Sebelum Selesai
- [ ] **Setelah mengubah `backend/`:** wajib jalankan dan pastikan lulus tanpa error:
  ```bash
  cd backend && npx tsc --noEmit && npm run build
  ```
- [ ] **Setelah mengubah `ios/`:** wajib cek build melalui **Xcode MCP server** (jika aktif), atau sebagai fallback CLI jalankan:
  ```bash
  cd ios && xcodebuild -project KosFlow.xcodeproj -scheme KosFlow -configuration Debug -sdk iphonesimulator ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build
  ```
- [ ] Pastikan `git status` tidak mengandung file `.env`, credential, atau artefak build sementara.
