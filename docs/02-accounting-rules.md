# 02 — Aturan Akuntansi & Integritas Finansial

Setiap perubahan pada skema database, service backend, maupun model iOS **wajib** mematuhi aturan akuntansi berikut tanpa pengecualian.

## 1. Tipe Data Nominal Uang (Zero Floating-Point Error)

- **PostgreSQL / Drizzle (`backend/src/db/schema.ts`):** Semua kolom nominal Rupiah (IDR) wajib memakai `bigint(..., { mode: 'number' })`.
- **TypeScript / Zod:** Validasi wajib `.int()` (dan `.positive()` untuk nominal transaksi/split/pelunasan) serta `Number.isSafeInteger(...)` di service.
- **Swift / iOS (`ios/KosFlow/Core/Network/APIModels.swift`):** Semua properti `*Idr` wajib bertipe `Int64`.
- **Dilarang keras** menggunakan `FLOAT`, `DOUBLE`, `REAL`, `Double`, atau `Float` untuk penyimpanan maupun kalkulasi saldo/pembagian.

## 2. Logika Akuntansi Talangan (Pemisahan 3 Komponen)

Ketika anggota **A** menalangi pengeluaran bersama (contoh: Wi-Fi Kos **Rp150.000** dari dompet BCA untuk A, B, C secara bagi rata):

| Komponen | Tabel & Kolom | Perubahan Nilai | Dampak |
| :--- | :--- | :--- | :--- |
| **Arus Kas Dompet** | `wallets.balance_idr` milik A | `-150000` (`totalAmountIdr`) | Saldo dompet berkurang sesuai uang riil yang keluar. |
| **Beban Pengeluaran Pribadi** | `transactions.personal_share_idr` | `50000` (porsi milik A saja) | Laporan `monthlyExpenseIdr` di `/api/v1/dashboard/summary` menjumlahkan `personal_share_idr`, **bukan** `total_amount_idr`, sehingga pengeluaran pribadi A tidak membengkak jadi Rp150.000. |
| **Piutang / Utang Grup** | `expense_splits` | A→A: `50000` (`settled`); A→B: `50000` (`unpaid`); A→C: `50000` (`unpaid`) | Menjadi sumber perhitungan piutang A (`+100000`) dan utang B/C (`-50000` masing-masing). |

Catatan tipe transaksi lain:
- `income`: menambah `wallets.balance_idr` sebesar `totalAmountIdr`; `personalShareIdr = 0`.
- `expense` (pribadi): mengurangi `wallets.balance_idr` sebesar `totalAmountIdr`; `personalShareIdr = totalAmountIdr`.
- `transfer`: memotong `walletId` dan menambah `toWalletId` sebesar `totalAmountIdr`; `personalShareIdr = 0` (tidak dihitung sebagai pemasukan maupun pengeluaran cashflow).

## 3. Aturan Pembagian & Pembulatan Rupiah Deterministik

Implementasi acuan: `computeSplits()` di `backend/src/services/expense.service.ts`.

1. **Equal Split (`splitMethod: 'equal'`)**:
   - `baseShare = Math.floor(totalAmountIdr / participantCount)`
   - `remainder = totalAmountIdr - baseShare * participantCount` (bernilai `0 .. participantCount - 1`, misal Rp1–Rp2 pada pembagian 3 orang).
   - Seluruh `remainder` dibebankan secara deterministik kepada **pentalang (`payerMemberId`)** (atau peserta pertama jika pentalang tidak ikut dalam daftar peserta).
   - Contoh: `Rp20.000 / 3` → Pentalang = `Rp6.668`, Peserta lain = `Rp6.666` & `Rp6.666`. Total tepat `Rp20.000`.
2. **Exact Amount (`splitMethod: 'exact'`)**:
   - Setiap alokasi wajib bilangan bulat positif, tidak boleh ada `memberId` duplikat, dan jumlah seluruh alokasi wajib **tepat sama** dengan `totalAmountIdr` (jika meleset, tolak dengan `400 SplitSumMismatch`).

## 4. Transaksi Atomik (ACID) & Pelunasan FIFO

Semua operasi multi-baris wajib berjalan di dalam `db.transaction(async (tx) => { ... })` dengan row locking (`.for('update')`):

1. **`createGroupSplitExpense()`**:
   - Cek `idempotencyKey` (`userId + idempotencyKey`) lebih dulu; jika sudah ada, kembalikan hasil sebelumnya (`idempotentReplay: true`) tanpa memotong saldo ulang.
   - Kunci baris dompet (`.for('update')`), validasi kepemilikan `walletId`, validasi keanggotaan aktif pentalang dan seluruh peserta di `groupId`.
   - Potong `wallets.balance_idr` sebesar `totalAmountIdr`, insert `transactions`, dan insert seluruh baris `expense_splits` secara atomik.
2. **`confirmSettlement()`**:
   - Kunci baris `settlements` (`.for('update')`), pastikan pemanggil adalah kreditur sah (`toMember.userId === actorUserId`).
   - Lakukan guarded update `WHERE id = settlementId AND status = 'pending'` menjadi `'confirmed'` (tolak dengan `409` jika sudah pernah diproses).
   - **Perubahan saldo dompet tanpa cashflow income/expense:**
     - Jika `toWalletId` tersedia (milik kreditur): `wallets.balance_idr += amountIdr`.
     - Jika `fromWalletId` tersedia (milik debitur): `wallets.balance_idr -= amountIdr`.
     - **Dilarang** membuat baris `transactions` tipe `income` atau `expense` saat settlement dikonfirmasi agar uang pengganti talangan tidak mendistorsi laporan cashflow bulanan.
   - **Alokasi FIFO ke `expense_splits`:** Ambil baris `expense_splits` (`creditorMemberId = toMemberId`, `debtorMemberId = fromMemberId`, `status IN ('unpaid', 'partial')`) terurut `createdAt ASC, id ASC` (`.for('update')`), lalu alokasikan `amountIdr` secara berurutan hingga habis (`partial` atau `settled`).

## 5. Debt Simplification & Aturan Soft-Leave

- **Net Balance (`getSimplifiedGroupDebts`)**:
  - Dihitung dari akumulasi `expense_splits` (`creditor != debtor`: kreditur `+owedAmountIdr`, debitur `-owedAmountIdr`) dikurangi seluruh `settlements` berstatus `'confirmed'` (`fromMember +amountIdr`, `toMember -amountIdr`).
  - Greedy two-pointer mencocokkan kreditur terbesar (`net > 0`) dengan debitur terbesar (`net < 0`) untuk menghasilkan daftar transfer paling ringkas.
- **Soft-Delete & Soft-Leave**:
  - Dompet dan anggota grup tidak di-hard-delete jika masih memiliki riwayat (`isArchived = true` / `isActive = false, leftAt = now()`).
  - `softLeaveGroup()` **wajib menolak (`409 UnsettledGroupBalance`)** jika `netBalanceIdr !== 0`.
