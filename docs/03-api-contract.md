# 03 — Kontrak REST API (`/api/v1/*`)

Dokumentasi interaktif otomatis tersedia di:
- **OpenAPI 3.0 JSON:** `GET /openapi.json`
- **Swagger UI:** `GET /docs`
- **Healthcheck:** `GET /health` (Publik)

Seluruh payload menggunakan `Content-Type: application/json` (UTF-8), timestamp ISO 8601 (UTC), dan nominal Rupiah berupa **integer (`BIGINT`)**.

## 1. Autentikasi & Format Error Standar

### Header Wajib Endpoint Terproteksi
```http
Authorization: Bearer <JWT_ACCESS_TOKEN>
```
- Token ditandatangani dengan `HS256` (`issuer: "kosflow-api"`, `audience: "kosflow-ios"`).
- Request `POST`/`PATCH` menyertakan header `Idempotency-Key: <uuid>` dari klien iOS.

### Format Error JSON Standar
Seluruh domain error (`AppError`), kegagalan auth, rate limit, dan internal error dikembalikan dalam format seragam:

```json
{
  "error": "ErrorCode",
  "message": "Pesan kesalahan yang jelas (Bahasa Indonesia)"
}
```

Status kode standar:
- `400`: Validasi Zod / nominal tidak valid (`SplitSumMismatch`, `InvalidAmount`, `InvalidGroupParticipants`)
- `401`: Token tidak ada / kedaluwarsa / kredensial salah (`Unauthorized`, `InvalidCredentials`, `InvalidAppleToken`)
- `403`: Bukan pemilik resource / bukan anggota aktif grup / bukan kreditur sah (`NotGroupMember`, `NotSettlementCreditor`)
- `404`: Resource tidak ditemukan (`WalletNotFound`, `DefaultWalletNotFound`, `GroupNotFound`, `SettlementNotFound`, `InvalidInviteCode`)
- `409`: Konflik state (`EmailAlreadyExists`, `AlreadyGroupMember`, `SettlementAlreadyProcessed`, `UnsettledGroupBalance`)
- `429`: Rate limit terlampaui (`TooManyRequests`, dilengkapi header `Retry-After` & `X-RateLimit-*`)
- `500`: Kesalahan server internal (`InternalServerError`)

## 2. Daftar Seluruh Endpoint

### A. Auth (`backend/src/routes/auth.routes.ts`)
| Method | Endpoint | Auth | Rate Limit | Deskripsi |
| :--- | :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | Publik | Ya (20 req/15m) | Registrasi `name`, `email`, `password` (min 8 char, bcrypt cost 12) → JWT |
| `POST` | `/api/v1/auth/login` | Publik | Ya (20 req/15m) | Login `email` & `password` → JWT |
| `POST` | `/api/v1/auth/apple` | Publik | Ya (20 req/15m) | Verifikasi `identityToken` Apple via JWKS (`jose`) + upsert user → JWT |

### B. Wallets (`backend/src/routes/wallets.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/wallets` | Bearer JWT (Owner) | Daftar dompet aktif milik `userId` (`isDefault DESC, createdAt ASC`) |
| `POST` | `/api/v1/wallets` | Bearer JWT (Owner) | Buat dompet (`cash`/`bank`/`ewallet`, `initialBalanceIdr`, `isDefault`) |
| `PATCH` | `/api/v1/wallets/:id` | Bearer JWT (Owner) | Ubah nama/tipe, set `isDefault` (atomik 1 default per user), atau arsipkan (`isArchived`) |

### C. Transactions & Dashboard (`backend/src/routes/transactions.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/transactions` | Bearer JWT (Owner) | Riwayat transaksi user (filter `type`, `walletId`, `groupId`, `limit`, `offset`) |
| `POST` | `/api/v1/transactions` | Bearer JWT (Owner) | Catat `income`, `expense`, `transfer`, `group_split`, atau transaksi Apple Shortcut |
| `GET` | `/api/v1/dashboard/summary` | Bearer JWT (Owner) | Ringkasan bulanan (`?month=YYYY-MM`): total saldo dompet, pemasukan, beban pribadi (`personalShareIdr`), cashflow bersih, total piutang, total utang |

### D. Groups (`backend/src/routes/groups.routes.ts`)
| Method | Endpoint | Auth | Rate Limit | Deskripsi |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/groups` | Bearer JWT | — | Daftar grup aktif yang diikuti user |
| `POST` | `/api/v1/groups` | Bearer JWT | — | Buat grup baru dengan kode undangan 6 karakter unik + pembuat sebagai `admin` |
| `POST` | `/api/v1/groups/join` | Bearer JWT | Ya (15 req/15m) | Gabung grup dengan `inviteCode` (6 karakter, case-insensitive) |
| `GET` | `/api/v1/groups/:id/balances` | Bearer JWT (Active Member) | — | Daftar `memberBalances` dan `simplifiedDebts` (Debt Simplification) |
| `POST` | `/api/v1/groups/:id/leave` | Bearer JWT (Active Member) | — | Soft-leave (`isActive = false`); ditolak (`409`) jika `netBalanceIdr !== 0` |
| `POST` | `/api/v1/groups/:id/guests` | Bearer JWT (Active Member) | — | Tambah Guest Member (`userId: null`, `isGuest: true`) ke grup |

### E. Settlements (`backend/src/routes/settlements.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/groups/:id/settlements` | Bearer JWT (Active Member) | Daftar riwayat & pengajuan pelunasan di grup |
| `POST` | `/api/v1/groups/:id/settlements` | Bearer JWT (Active Member) | Ajukan pelunasan status `pending` (opsional `fromWalletId`, `ocrExtractedAmountIdr`, `ocrRawSnippet`) |
| `PATCH` | `/api/v1/settlements/:id/confirm` | Bearer JWT (Creditor) | Konfirmasi pelunasan atomik (`pending -> confirmed`), update dompet (tanpa cashflow), alokasi FIFO ke `expense_splits` |
| `PATCH` | `/api/v1/settlements/:id/reject` | Bearer JWT (Creditor) | Tolak pelunasan (`pending -> rejected`) dengan `reason` (min. 3 karakter) tanpa mengubah saldo dompet/utang |
| `GET` | `/api/v1/settlements/match-candidates` | Bearer JWT | Cocokkan `?amountIdr=&toleranceIdr=` hasil OCR dengan pelunasan `pending` milik user |

## 3. Kontrak Khusus Apple Shortcuts

### 3.1 Pencatatan Cepat (`POST /api/v1/transactions`)
Digunakan oleh `LogTransactionIntent` saat berjalan di background (`openAppWhenRun = false`):

- **Headers wajib:** `Authorization: Bearer <token>` dan `Idempotency-Key: <uuid>`
- **Body minimal:**
```json
{
  "type": "expense",
  "useDefaultWallet": true,
  "totalAmountIdr": 25000,
  "note": "Kopi susu",
  "source": "shortcut",
  "idempotencyKey": "550e8400-e29b-41d4-a716-446655440000"
}
```
- **Perilaku server:**
  - Memilih otomatis dompet `wallets` milik user dengan `isDefault = true AND isArchived = false` (mengembalikan `404 DefaultWalletNotFound` jika belum diset).
  - Jika `idempotencyKey` yang sama dikirim ulang (misalnya karena retry cold start), server mengembalikan transaksi existing dengan `idempotentReplay: true` tanpa memotong saldo lagi.

### 3.2 Pencocokan OCR Bukti Transfer (`GET /api/v1/settlements/match-candidates`)
Digunakan oleh `VerifyTransferIntent` sebelum dialog konfirmasi 1-tap:

- **Query params:** `amountIdr` (wajib, integer positif hasil OCR) dan `toleranceIdr` (opsional, default `5000`).
- **Response `200`:**
```json
{
  "queriedAmountIdr": 50000,
  "exactMatches": [
    {
      "settlement": { "id": "...", "amountIdr": 50000, "status": "pending" },
      "groupName": "Kos Melati Lt. 2",
      "fromDisplayName": "Budi",
      "toDisplayName": "Andi",
      "viewerRole": "creditor",
      "exactMatch": true,
      "amountDiffIdr": 0
    }
  ],
  "nearMatches": []
}
```
- Hanya kandidat dengan `viewerRole === "creditor"` yang boleh dilanjutkan ke `PATCH /api/v1/settlements/:id/confirm` setelah persetujuan eksplisit pengguna.
