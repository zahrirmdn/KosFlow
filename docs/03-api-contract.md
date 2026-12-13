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
| `GET` | `/api/v1/auth/me` | Bearer JWT | — | Ambil profil user saat ini (`avatarUrl`, `phoneNumber`, `hasPassword`, `paydayDay`, `paymentAccountInfo`) |
| `PATCH` | `/api/v1/auth/me` | Bearer JWT | — | Perbarui `displayName`, `phoneNumber`, `avatarUrl`, `paymentAccountInfo`, dan `paydayDay` (`1..28`) |
| `POST` | `/api/v1/auth/change-password` | Bearer JWT | — | Ubah kata sandi akun email (`currentPassword`, `newPassword`; ditolak `400` untuk akun Apple-only) |
| `DELETE` | `/api/v1/auth/account` | Bearer JWT | — | Hapus akun mandiri; ditolak `409` jika masih ada utang/piutang grup aktif |

### B. Wallets (`backend/src/routes/wallets.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/wallets` | Bearer JWT (Owner) | Daftar dompet milik `userId` (`isDefault DESC, createdAt ASC`) beserta `institutionCode` & `cardNumber`; dukung `?includeArchived=true` untuk menyertakan dompet terarsip |
| `POST` | `/api/v1/wallets` | Bearer JWT (Owner) | Buat dompet (`cash`/`bank`/`ewallet`, `initialBalanceIdr`, `isDefault`, opsional `institutionCode` & `cardNumber`) |
| `PATCH` | `/api/v1/wallets/:id` | Bearer JWT (Owner) | Ubah nama/tipe/`institutionCode`/`cardNumber`, set `isDefault` (atomik 1 default per user), atau arsipkan/pulihkan (`isArchived: true/false`) |

### C. Transactions & Dashboard (`backend/src/routes/transactions.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/transactions` | Bearer JWT (Owner) | Riwayat transaksi user (filter `type`, `walletId`, `groupId`, `limit`, `offset`, `deletedAt IS NULL`) |
| `POST` | `/api/v1/transactions` | Bearer JWT (Owner) | Catat `income`, `expense`, `transfer`, `group_split`, atau transaksi Apple Shortcut |
| `GET` | `/api/v1/transactions/:id` | Bearer JWT (Owner / Group Member) | Detail lengkap transaksi beserta item, split, dan rekening tujuan pentalang |
| `PATCH` | `/api/v1/transactions/:id` | Bearer JWT (Owner / Group Admin) | Perbarui nominal, dompet, tanggal, catatan, rincian item, dan hitung ulang `expense_splits` secara ACID (`409` jika split sudah ada pelunasan) |
| `DELETE` | `/api/v1/transactions/:id` | Bearer JWT (Owner / Group Admin) | Soft-delete transaksi + pembalikan saldo dompet, `expense_splits`, `bill_payments`, dan `goal_contributions` secara ACID (`409` jika split sudah ada pelunasan) |
| `GET` | `/api/v1/dashboard/summary` | Bearer JWT (Owner) | Ringkasan siklus gajian (`?month=YYYY-MM`): total saldo dompet, pemasukan, beban pribadi (`personalShareIdr`), `monthlyBudgetLimitIdr` & `monthlyPersonalBurdenActualIdr` (`expense + bill + debt`), cashflow bersih, total piutang, total utang |

### D. Groups (`backend/src/routes/groups.routes.ts`)
| Method | Endpoint | Auth | Rate Limit | Deskripsi |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/groups` | Bearer JWT | — | Daftar grup aktif yang diikuti user (`deleted_at IS NULL`) |
| `GET` | `/api/v1/groups/:id` | Bearer JWT (Active Member) | — | Detail metadata grup aktif (`deleted_at IS NULL`) |
| `POST` | `/api/v1/groups` | Bearer JWT | — | Buat grup baru dengan kode undangan 6 karakter unik + pembuat sebagai `admin` |
| `POST` | `/api/v1/groups/join` | Bearer JWT | Ya (15 req/15m) | Gabung grup dengan `inviteCode` (6 karakter, case-insensitive, `deleted_at IS NULL`) |
| `GET` | `/api/v1/groups/:id/balances` | Bearer JWT (Active Member) | — | Daftar `memberBalances` dan `simplifiedDebts` (Debt Simplification) |
| `GET` | `/api/v1/groups/:id/members` | Bearer JWT (Group Admin) | — | Daftar anggota grup (`active`, `pending`, `inactive`) beserta saldo bersih masing-masing |
| `DELETE` | `/api/v1/groups/:id/members/:memberId` | Bearer JWT (Group Admin) | — | Hapus/nonaktifkan anggota (tolak `403` non-Admin, `400` diri sendiri, `409` saldo/pending != 0) |
| `DELETE` | `/api/v1/groups/:id` | Bearer JWT (Group Admin) | — | Soft-delete grup (`groups.deleted_at`); tolak `403` non-Admin atau `409` jika ada saldo/pelunasan pending |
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

### F. Budgets — 5-Bucket Planning (`backend/src/routes/budgets.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/budgets` | Bearer JWT (Owner) | Ringkasan anggaran 5-bucket (`?month=YYYY-MM`): `rolloverBalanceIdr`, `personalBurdenLimitIdr`, `personalBurdenActualIdr`, ringkasan per bucket, status `on_track`/`over_budget`, serta breakdown & daftar kategori |
| `PUT` | `/api/v1/budgets` | Bearer JWT (Owner) | Simpan/perbarui target anggaran (`expectedAmountIdr`) per kategori untuk bulan `YYYY-MM` |

### G. Recurring Bills & Debt Tracker (`backend/src/routes/bills.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/bills` | Bearer JWT (Owner) | Daftar tagihan/cicilan aktif milik user beserta status bulan `?month=YYYY-MM` (`paid`, `unpaid`, `overdue`) |
| `POST` | `/api/v1/bills` | Bearer JWT (Owner) | Tambah tagihan/cicilan rutin baru (`billType`: `bill` / `debt`, `dueDay`: 1–31) |
| `PATCH` | `/api/v1/bills/:id` | Bearer JWT (Owner) | Perbarui detail tagihan/cicilan rutin (`title`, `amountIdr`, `dueDay`, `walletId`, `categoryId`, `isActive`) |
| `DELETE` | `/api/v1/bills/:id` | Bearer JWT (Owner) | Nonaktifkan/hapus tagihan rutin (soft-deactivate jika sudah ada riwayat `bill_payments`) |
| `POST` | `/api/v1/bills/:id/pay` | Bearer JWT (Owner) | Bayar tagihan untuk `monthKey` (`YYYY-MM`) secara ACID: potong dompet, buat transaksi, dan catat `bill_payments` |

### H. Top Spending Analytics (`backend/src/routes/analytics.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/analytics/monthly` | Bearer JWT (Owner) | Daftar *Top Spending Categories* bulan `?month=YYYY-MM` terurut dari `totalIdr` terbesar (berbasis `personalShareIdr`) beserta `percentageBps` (`0–10000`) |

### I. Savings & Financial Goal Tracker (`backend/src/routes/goals.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/goals` | Bearer JWT (Owner) | Ringkasan Savings & Investment bulan `?month=YYYY-MM` serta daftar `financial_goals` beserta `steps` dan `contributions` terbaru |
| `POST` | `/api/v1/goals` | Bearer JWT (Owner) | Buat target keuangan/hidup baru (mendukung `steps` awal sekaligus) |
| `PATCH` | `/api/v1/goals/:id` | Bearer JWT (Owner) | Perbarui detail target (`areaOfLife`, `title`, `targetAmountIdr`, `reward`, `status`, `deadlineDate`, `walletId`) |
| `DELETE` | `/api/v1/goals/:id` | Bearer JWT (Owner) | Hapus target milik user (cascade `steps` & `contributions`) |
| `POST` | `/api/v1/goals/:id/steps` | Bearer JWT (Owner) | Tambah langkah checklist pada target |
| `PATCH` | `/api/v1/goals/:id/steps/:stepId` | Bearer JWT (Owner) | Toggle `isCompleted`, edit `title`, atau ubah `sortOrder` langkah |
| `DELETE` | `/api/v1/goals/:id/steps/:stepId` | Bearer JWT (Owner) | Hapus langkah checklist |
| `POST` | `/api/v1/goals/:id/contribute` | Bearer JWT (Owner) | Setor dana atomik (`Idempotency-Key`), opsional potong dompet + catat transaksi pos `savings`, tambah `currentAmountIdr`, auto-complete |

### J. Media Upload Presign (`backend/src/routes/uploads.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/uploads/presign` | Bearer JWT | Validasi MIME (`image/jpeg`, `image/png`, `image/webp`) & batas `<= 500 KB`; hasilkan presigned PUT URL Cloudflare R2 (atau `503 StorageNotConfigured` jika env `R2_*` belum diisi) |

### K. AI Receipt Parser (`backend/src/routes/ocr.routes.ts`)
| Method | Endpoint | Auth | Deskripsi |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/ocr/parse-receipt` | Bearer JWT | Parsing struk belanja/bukti pembayaran secara *in-memory* via Multimodal Gemini Flash + deterministic integer sanity check; mengembalikan `503` terstruktur bila `GEMINI_API_KEY` belum diset atau limit `429` tercapai agar iOS otomatis *fallback* ke OCR lokal |

## 3. Kontrak Detail Endpoint v1.2

### 3.1 `GET /api/v1/budgets?month=YYYY-MM` & `PUT /api/v1/budgets`
- **Response `GET 200`:**
```json
{
  "month": "2026-12",
  "rolloverBalanceIdr": 1250000,
  "totalExpectedExpenseIdr": 2500000,
  "totalActualExpenseIdr": 1450000,
  "totalRemainingExpenseIdr": 1050000,
  "personalBurdenLimitIdr": 2000000,
  "personalBurdenActualIdr": 1200000,
  "status": "on_track",
  "buckets": [
    {
      "bucket": "expense",
      "expectedIdr": 1200000,
      "actualIdr": 650000,
      "remainingIdr": 550000,
      "status": "on_track"
    }
  ],
  "categories": [
    {
      "categoryId": "...",
      "categoryName": "Makan & Minum",
      "bucket": "expense",
      "type": "expense",
      "icon": "fork.knife",
      "colorHex": "#F97316",
      "expectedIdr": 800000,
      "actualIdr": 420000,
      "remainingIdr": 380000,
      "status": "on_track"
    }
  ]
}
```
- `personalBurdenLimitIdr` menjumlahkan `expectedIdr` khusus bucket `expense`, `bill`, dan `debt` (`0` bila belum diatur), konsisten dengan `monthlyBudgetLimitIdr` pada `GET /api/v1/dashboard/summary`.
- `personalBurdenActualIdr` menjumlahkan `actualIdr` (`personalShareIdr`) khusus bucket `expense`, `bill`, dan `debt`, konsisten dengan `monthlyPersonalBurdenActualIdr` pada `GET /api/v1/dashboard/summary`.
- **Request `PUT /api/v1/budgets`:**
```json
{
  "month": "2026-12",
  "items": [
    { "categoryId": "<uuid>", "expectedAmountIdr": 800000 }
  ]
}
```
- **Response `PUT 200`:** Mengembalikan payload ringkasan `GET /api/v1/budgets` terbaru.

### 3.2 `GET /api/v1/bills?month=YYYY-MM`, `POST /api/v1/bills`, `POST /api/v1/bills/:id/pay`
- **Request `POST /api/v1/bills`:** `{ title, categoryId, walletId?, billType: "bill" | "debt", amountIdr, dueDay }`
- **Request `POST /api/v1/bills/:id/pay`:** `{ monthKey?: "YYYY-MM", walletId?: "<uuid>", amountIdr?: 150000, note?: "..." }`
- **Error `409 BillAlreadyPaid`:** Jika tagihan sudah tercatat lunas di `bill_payments` untuk `(recurringBillId, monthKey)`.

### 3.3 `GET /api/v1/analytics/monthly?month=YYYY-MM`
- **Response `200`:**
```json
{
  "month": "2026-12",
  "totalSpendingIdr": 1450000,
  "categories": [
    {
      "categoryId": "<uuid or null>",
      "categoryName": "Makan & Minum",
      "bucket": "expense",
      "icon": "fork.knife",
      "colorHex": "#F97316",
      "totalIdr": 650000,
      "percentageBps": 4483
    }
  ]
}
```
- Catatan: `percentageBps` menggunakan basis point integer (`4483` = `44,83%`) sehingga seluruh kalkulasi backend tetap bebas floating-point.

### 3.4 `GET /api/v1/goals?month=YYYY-MM` & `POST /api/v1/goals/:id/contribute`
- **Response `GET 200`:**
```json
{
  "month": "2026-12",
  "summary": {
    "monthlySavingTargetIdr": 500000,
    "monthlySavingActualIdr": 250000,
    "totalAccumulatedIdr": 1750000,
    "activeGoalsCount": 2,
    "completedGoalsCount": 1
  },
  "goals": [
    {
      "id": "...",
      "areaOfLife": "Keuangan",
      "title": "Dana Darurat Kos 3 Bulan",
      "targetAmountIdr": 3000000,
      "currentAmountIdr": 1500000,
      "reward": "Makan enak akhir bulan",
      "status": "in_progress",
      "deadlineDate": "2027-06-01T00:00:00.000Z",
      "walletId": "...",
      "steps": [],
      "contributions": []
    }
  ]
}
```
- **Request `POST /api/v1/goals/:id/contribute`:** `{ amountIdr, walletId?: "<uuid>" | null, note?: "..." }` (menyertakan header `Idempotency-Key: <uuid>`).
- **Response `POST 201` (atau `200` jika `idempotentReplay: true`):** `{ goal, contribution, transaction, walletBalanceIdr, idempotentReplay }`.

### 3.5 Endpoint v2.0–v2.2 (`auth/me`, `auth/change-password`, `auth/account`, `uploads/presign`)
- **Objek `user` (`register`, `login`, `apple`, `GET /auth/me`, `PATCH /auth/me`)**:
  - Menyertakan `avatarUrl?: string | null`, `phoneNumber?: string | null`, `hasPassword: boolean`, `paymentAccountInfo?: string | null`, `paydayDay: number`.
- **`PATCH /api/v1/auth/me`**: `{ displayName?, phoneNumber?: string | null, avatarUrl?: string | null, paymentAccountInfo?, paydayDay? }` (`paydayDay` `1..28`; `avatarUrl` menerima `null`, URL `https://...`, atau `data:image/jpeg;base64,...` maks `160.000` karakter) → `{ user }`.
- **`POST /api/v1/auth/change-password`**: `{ currentPassword, newPassword }` (`newPassword` min 8 karakter, kombinasi huruf & angka) → `200 { changed: true, message }` (`400` jika akun Apple tanpa password, `401` jika `currentPassword` salah).
- **`GET /api/v1/groups/:id/balances`**: Setiap item pada `memberBalances` turut menyertakan `avatarUrl?: string | null` milik anggota grup aktif agar foto profil muncul di daftar anggota grup.
- **`DELETE /api/v1/auth/account`**: Mengembalikan `200 { deleted: true }` jika semua grup lunas (`Rp0`), atau `409` `{ error: "UnsettledGroupBalance", message: "...", unsettledGroups: [...] }`.
- **`POST /api/v1/uploads/presign`**: `{ contentType, sizeBytes, filename? }` (`<= 512000` bytes) → `{ uploadUrl, objectKey, publicUrl?, expiresInSeconds }` atau `503 StorageNotConfigured` bila `R2_*` belum dikonfigurasi.

### 3.6 Endpoint v2.1 (Itemized Split Receipts & `GET /api/v1/transactions/:id`)
- **Pembaruan `POST /api/v1/transactions`**:
  - Menerima field opsional `receiptUrl?: string | null` dan `items?: [{ name, quantity, unitPriceIdr, subtotalIdr, assignedMemberId?: uuid | null }]`.
  - Pada `type = "group_split"` dengan `items` (dan `splitMethod = "equal"`): backend menghitung `assignedItems` (100% ke `assignedMemberId`) + `sharedPoolIdr` dibagi rata ke `participantMemberIds` dalam satu `db.transaction` yang juga menyimpan `transaction_items`.
- **`GET /api/v1/transactions/:id`**:
  - Akses diizinkan untuk pemilik transaksi (`tx.userId === userId`) **atau** anggota aktif pada `group_id` transaksi tersebut (`403` jika bukan).
  - **Response `200`:**
    ```json
    {
      "transaction": {
        "id": "...", "type": "group_split", "totalAmountIdr": 120000,
        "personalShareIdr": 40000, "receiptUrl": "https://...", "note": "Makan Malam Kos",
        "occurredAt": "2026-12-09T12:00:00.000Z"
      },
      "group": { "id": "...", "name": "Kos Melati" },
      "wallet": { "id": "...", "name": "BCA Utama" },
      "category": { "id": "...", "name": "Makan & Minum" },
      "payer": { "memberId": "...", "displayName": "Zahri" },
      "payerPaymentAccount": {
        "rawText": "BCA 1234567890 a.n. Zahri",
        "bankName": "BCA",
        "accountNumber": "1234567890",
        "accountHolder": "Zahri"
      },
      "items": [
        {
          "id": "...", "name": "Nasi Goreng", "quantity": 1,
          "unitPriceIdr": 25000, "subtotalIdr": 25000,
          "assignedMemberId": "...", "assignedMemberName": "Budi", "sortOrder": 0
        }
      ],
      "splits": [
        {
          "id": "...", "creditorMemberId": "...", "creditorName": "Zahri",
          "debtorMemberId": "...", "debtorName": "Budi",
          "owedAmountIdr": 65000, "paidAmountIdr": 0, "status": "unpaid"
        }
      ],
      "viewerMemberId": "..."
    }
    ```
- **`DELETE /api/v1/transactions/:id`**:
  - Akses diizinkan untuk pemilik transaksi (`tx.userId === userId`) **atau** Admin aktif pada `group_id` transaksi tersebut (`403` jika bukan). Menolak `409 Conflict` jika tipe `settlement` atau memiliki `expense_splits` dengan `paidAmountIdr > 0` / `status !== 'unpaid'`.
  - **Response `200`:**
    ```json
    {
      "deletedTransactionId": "...",
      "reversedWalletId": "...",
      "walletBalanceIdr": 500000,
      "reversedToWalletId": null,
      "toWalletBalanceIdr": null,
      "reopenedBillMonthKey": null,
      "adjustedGoalId": null,
      "message": "Catatan transaksi berhasil dihapus dan saldo dompet telah dikembalikan."
    }
    ```


## 4. Kontrak Pencatatan Dompet Default & Pencocokan OCR

### 4.1 Pencatatan Dompet Default (`POST /api/v1/transactions`)
Dapat memakai `useDefaultWallet: true` dengan `Idempotency-Key`:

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

### 4.2 Pencocokan OCR Bukti Transfer (`GET /api/v1/settlements/match-candidates`)
Digunakan oleh `QuickVerifyOCRSheet` setelah ekstraksi nominal via Apple Vision:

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

### 4.3 AI Receipt Parser & Graceful Local Fallback (`POST /api/v1/ocr/parse-receipt`)
Digunakan oleh `ReceiptScanService` (`QuickScanExpenseSheet`, `GroupSplitExpenseSheet`, `DashboardQuickSplitSheet`) dengan pemrosesan gambar **100% *in-memory*** (tidak disimpan permanen di server/database):

- **Request `POST /api/v1/ocr/parse-receipt`:**
```json
{
  "imageBase64": "<base64 max 700000 chars (~500 KB)>",
  "mimeType": "image/jpeg",
  "categories": ["Makan & Minum", "Transportasi", "Belanja", "Utilitas Kos", "Hiburan", "Lainnya"]
}
```
- **Model & Fallback Backend:**
  - Memanggil Gemini REST API (`GEMINI_MODEL` dari env, default `gemini-3.8-flash`) dengan `temperature: 0` dan `responseSchema` JSON terstruktur.
  - Jika primary model merespons `429` atau `404`, backend mencoba sekali fallback ke `gemini-3.1-flash-lite`.
  - Jika `GEMINI_API_KEY` belum dikonfigurasi (`AiOcrNotConfigured`) atau kuota/limit tetap `429` / gagal (`AiOcrUnavailable`), backend mengembalikan **HTTP `503`** terstruktur `{ error, message }` agar klien iOS langsung *fallback* mulus ke `ReceiptItemScanner` (Apple Vision lokal) tanpa kegagalan UI.
- **Deterministic Sanity Check & Aturan Data:**
  - Seluruh nominal Rupiah wajib integer `BIGINT` (`>= 0`, bebas `FLOAT`, desimal sen `,00`/`.00` dibuang).
  - Harga tiap barang pada `items` **murni sesuai yang tertulis di struk** (tidak dipotong/diskalakan oleh diskon atau voucher).
  - Baris non-barang (`Paid`, `Subtotal`, `Total Sum`, `Voucher Diskon`, `Biaya Pengiriman`, `Biaya Layanan`, `Pajak`, `Cash`, `Kembalian`) tidak dimasukkan ke `items`. Untuk bukti transfer/QRIS tanpa rincian barang, `items` dikembalikan sebagai `[]`.
  - `adjustmentIdr` dihitung deterministik sebagai `items.length > 0 ? totalAmountIdr - itemsSubtotalIdr : 0`.
  - Kolom catatan/keterangan tidak diisi dari hasil OCR (tetap `""` di klien agar diisi manual oleh pengguna).
- **Response `200`:**
```json
{
  "totalAmountIdr": 41000,
  "itemsSubtotalIdr": 56000,
  "adjustmentIdr": -15000,
  "transactionDate": "2026-12-09",
  "suggestedCategoryName": "Makan & Minum",
  "items": [
    {
      "name": "Ayam Bakar Kalasan/Potong",
      "quantity": 2,
      "unitPriceIdr": 24000,
      "subtotalIdr": 48000
    },
    {
      "name": "Terong goreng /1pcs",
      "quantity": 1,
      "unitPriceIdr": 8000,
      "subtotalIdr": 8000
    }
  ],
  "parserSource": "ai"
}
```
