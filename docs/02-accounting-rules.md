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

## 5. Debt Simplification, Soft-Leave, Kelola Anggota & Hapus Grup

- **Net Balance (`getSimplifiedGroupDebts`)**:
  - Dihitung dari akumulasi `expense_splits` (`creditor != debtor`: kreditur `+owedAmountIdr`, debitur `-owedAmountIdr`) dikurangi seluruh `settlements` berstatus `'confirmed'` (`fromMember +amountIdr`, `toMember -amountIdr`).
  - Greedy two-pointer mencocokkan kreditur terbesar (`net > 0`) dengan debitur terbesar (`net < 0`) untuk menghasilkan daftar transfer paling ringkas.
- **Soft-Delete & Soft-Leave**:
  - Dompet dan anggota grup tidak di-hard-delete jika masih memiliki riwayat (`isArchived = true` / `isActive = false, leftAt = now()`).
  - `softLeaveGroup()` **wajib menolak (`409 UnsettledGroupBalance`)** jika `netBalanceIdr !== 0`.
- **Hapus Anggota oleh Admin (`DELETE /api/v1/groups/:id/members/:memberId`)**:
  - Hanya **Admin grup** (`role = 'admin'` atau `created_by_user_id`) yang dapat menghapus anggota, dan dilarang menghapus dirinya sendiri (`400 CannotRemoveSelf`).
  - Wajib menolak **`409 UnsettledGroupBalance`** jika `netBalanceIdr !== 0` atau anggota terlibat dalam pengajuan pelunasan berstatus `pending`.
  - Jika anggota belum memiliki riwayat `transactions` / `expense_splits` / `settlements` / `transaction_items` di grup tersebut, baris `group_members` dihapus permanen; jika sudah memiliki riwayat historis, status diset nonaktif (`is_active = false`, `is_removed_by_admin = true`, `left_at = now()`) agar rincian transaksi historis tidak rusak.
- **Hapus Grup oleh Admin (`DELETE /api/v1/groups/:id`)**:
  - Hanya **Admin grup** yang diizinkan (`403 GroupAdminRequired` bagi non-Admin).
  - Wajib menolak **`409 UnsettledGroupBalance`** jika ada anggota dengan `netBalanceIdr !== 0`, `expense_splits` yang belum lunas, atau `settlements` berstatus `pending`.
  - Jika seluruh saldo sudah tepat `Rp0`, grup di-soft-delete secara atomik (`groups.deleted_at = now()`, `groups.is_archived = true`) dan seluruh keanggotaan aktif dinonaktifkan (`is_active = false`, `left_at = now()`) tanpa menghapus catatan `transactions` pribadi di dompet anggota.
  - Seluruh query daftar/join/detail grup wajib memfilter `groups.deleted_at IS NULL`.

## 6. Aturan 5-Bucket Budgeting, Rollover Saldo, & Tagihan Rutin (v1.2)

### 6.1 Pemetaan 5 Bucket (`categories.bucket`)
Seluruh kategori berada pada tepat satu dari 5 pos arus kas berikut (selaras dengan template *Laporan Keuangan Pribadi*):
1. **`income` (Pendapatan)**: Pemasukan (Gaji / Uang Saku, Bonus / Lainnya). Realisasi dihitung dari `SUM(transactions.total_amount_idr)` pada tipe `income`.
2. **`expense` (Pengeluaran)**: Pengeluaran harian (Makan & Minum, Transportasi, Belanja, Hiburan, Lainnya). Transaksi pengeluaran tanpa kategori (`categoryId = null`) juga masuk ke bucket `expense`.
3. **`bill` (Tagihan)**: Tagihan rutin kos & utilitas (Sewa & Utilitas Kos, Listrik & Air, Internet & Wi-Fi).
4. **`debt` (Hutang / Cicilan)**: Utang pribadi & cicilan rutin (Cicilan / PayLater, Angsuran Pinjaman).
5. **`savings` (Tabungan & Investasi)**: Alokasi tabungan & dana darurat (Tabungan Kos, Dana Darurat).

### 6.2 Realisasi Anggaran Berbasis `personalShareIdr`
- Pada bucket pengeluaran (`expense`, `bill`, `debt`, `savings`), nilai realisasi (`actualIdr`) **wajib** menjumlahkan `transactions.personal_share_idr` dari transaksi bertipe `expense` dan `group_split` (bukan `total_amount_idr`), sehingga uang talangan anggota kos tidak menggelembungkan serapan anggaran pribadi.
- Transaksi `transfer` antar dompet tidak dihitung sebagai realisasi anggaran.

### 6.3 Formula Rollover Saldo Awal Bulan (`rolloverBalanceIdr`)
Untuk periode `YYYY-MM` pada siklus gajian user (`start = getBillingCycleRange(periodMonth, paydayDay).start`):
- Jika user menyetel nominal rollover manual untuk periode tersebut, gunakan nilai manual tersebut.
- Jika tidak ada rollover manual, hitung murni dari arus kas bersih transaksi historis sebelum awal periode (`occurredAt < start`, `deleted_at IS NULL`, non-transfer & non-settlement):
  - `+totalAmountIdr` untuk setiap `transactions` tipe `income` (`occurredAt < start`)
  - `-personalShareIdr` untuk setiap `transactions` tipe `expense` atau `group_split` (`occurredAt < start`)
- Jika belum ada transaksi sebelum `start`, maka `rolloverBalanceIdr = 0` (`Rp0`).
- Seluruh operasi dilakukan dalam integer `BIGINT` (`Int64`).

### 6.4 Status Anggaran (`on_track` vs `over_budget`)
- Untuk setiap kategori & bucket pengeluaran (`expense`, `bill`, `debt`, `savings`):
  - `remainingIdr = expectedIdr - actualIdr`
  - Status `'over_budget'` jika `expectedIdr > 0 && actualIdr > expectedIdr`; selain itu `'on_track'`.
- Untuk bucket `income`: status selalu `'on_track'` (kelebihan pemasukan tidak dianggap melampaui batas).
- Status keseluruhan 5-bucket mengikuti total 4 pos arus keluar (`totalExpectedExpenseIdr` vs `totalActualExpenseIdr`), serta total sisa pengeluaran dibandingkan pemasukan + rollover (`SISA >= 0` → `'on_track'`, `< 0` → `'over_budget'`).

### 6.5 Batas Beban Bulanan (*Single Source of Truth*)
Untuk menjamin keselarasan penuh antara layar **Beranda**, **Profil**, dan **Perencanaan & Analitik**, Batas Beban Bulanan **wajib** bersumber tunggal dari tabel `category_budgets` (tanpa nilai lokal terpisah):
- **`monthlyBudgetLimitIdr` (`personalBurdenLimitIdr` di `/budgets`)**: `SUM(category_budgets.expected_amount_idr)` pada periode siklus gajian aktif milik user khusus untuk kategori ber-bucket **`expense`**, **`bill`**, dan **`debt`** (`0` jika belum ada target yang diatur). Kategori pada bucket `savings` dan `income` tidak dimasukkan agar alokasi tabungan tidak dihitung sebagai beban pengeluaran.
- **`monthlyPersonalBurdenActualIdr` (`personalBurdenActualIdr` di `/budgets`)**: `SUM(transactions.personal_share_idr)` dari transaksi aktif (`deleted_at IS NULL`, `type IN ('expense', 'group_split')`) dalam rentang `[start, end)` siklus aktif pada kategori ber-bucket **`expense`**, **`bill`**, dan **`debt`** (termasuk pengeluaran tanpa kategori yang default ke bucket `expense`, dan mengecualikan `savings`, `income`, maupun `transfer`).
- Status Beban Pribadi di Beranda: `"Target Belum Diatur"` jika `monthlyBudgetLimitIdr == 0`, `"Melebihi Batas"` jika `monthlyBudgetLimitIdr > 0 && monthlyPersonalBurdenActualIdr > monthlyBudgetLimitIdr`, dan `"Sesuai Rencana"` jika `monthlyPersonalBurdenActualIdr <= monthlyBudgetLimitIdr`.

### 6.6 Transaksi ACID Pembayaran Tagihan Rutin (`payRecurringBill`)
- Berjalan dalam `db.transaction` dengan row lock `.for('update')` pada `recurring_bills` dan `wallets`.
- Mencegah pembayaran ganda pada `month_key` yang sama via pengecekan awal + `uniqueIndex (recurring_bill_id, month_key)` pada tabel `bill_payments` (`409 BillAlreadyPaid`).
- Memotong `wallets.balance_idr` sebesar `paidAmountIdr`, mencatat baris `transactions` (`type: 'expense'`, `categoryId: bill.categoryId`, `personalShareIdr: paidAmountIdr`), dan menyimpan `bill_payments` secara atomik.

## 7. Aturan Setoran Target Tabungan & Investasi (v1.3)

### 7.1 Transaksi ACID Setoran Dana (`contributeToGoal`)
Setiap setoran dana (`POST /api/v1/goals/:id/contribute`) wajib berjalan di dalam `db.transaction` dengan row lock `.for('update')` pada `financial_goals` (dan `wallets` jika `walletId` diisi):
1. **Idempotency (`Idempotency-Key`)**: Cek `goal_contributions` berdasarkan `(userId, idempotencyKey)`; jika sudah pernah diproses, kembalikan payload existing dengan `idempotentReplay: true` tanpa memotong saldo maupun menambah `currentAmountIdr` lagi.
2. **Pemotongan Dompet & Pencatatan Pos `savings`**:
   - Jika `walletId` dipilih: kunci baris dompet aktif milik user, kurangi `wallets.balance_idr` sebesar `amountIdr`, lalu buat baris `transactions` bertipe `'expense'` dengan `categoryId` kategori pos `'savings'` (`totalAmountIdr = amountIdr`, `personalShareIdr = amountIdr`).
   - Jika `walletId` kosong (`null`): `transactionId = null` (hanya mencatat progres setoran target tanpa memotong dompet di aplikasi).
3. **Update Akumulasi & Auto-Complete**:
   - Tambahkan `financial_goals.current_amount_idr += amountIdr` dalam integer `BIGINT`.
   - Jika `status === 'not_started'`, ubah otomatis ke `'in_progress'`.
   - Jika `target_amount_idr > 0` dan `current_amount_idr >= target_amount_idr`, ubah status otomatis ke `'completed'`.
4. **Ringkasan Savings & Investment Tracker (`GET /api/v1/goals?month=YYYY-MM`)**:
   - `monthlySavingTargetIdr`: jumlah `category_budgets.expected_amount_idr` pada kategori ber-`bucket = 'savings'` di bulan tersebut.
   - `monthlySavingActualIdr`: jumlah `goal_contributions.amount_idr` pada rentang bulan WIB `YYYY-MM` (serta realisasi pos `savings` pada `budgets`).
   - `totalAccumulatedIdr`: jumlah `financial_goals.current_amount_idr` seluruh target milik user (kecuali status tidak aktif bila ada; mencakup semua `financial_goals` aktif milik user).

## 8. Siklus Gajian (`payday_day`) & Penghapusan Akun (v2.0)

### 8.1 Rentang Periode Berbasis `payday_day`
- Setiap pengguna memiliki `users.payday_day` (`1..28`, default `1`).
- Untuk `monthKey = YYYY-MM`:
  - `start = YYYY-MM-<paydayDay>T00:00:00+07:00` (WIB)
  - `end = <nextMonth(YYYY-MM)>-<paydayDay>T00:00:00+07:00` (WIB)
  - Bila tanggal hari ini (WIB) berada sebelum `paydayDay`, siklus berjalan otomatis dipetakan ke bulan kalender sebelumnya (`resolveCurrentCycleMonthKey`).
- Seluruh kalkulasi periode pada `/dashboard/summary`, `/budgets`, `/analytics/monthly`, dan `/goals` menggunakan `getBillingCycleRange(monthKey, paydayDay)`.

### 8.2 Penghapusan Akun & Anonimisasi Grup (`DELETE /api/v1/auth/account`)
- Sebelum menghapus akun, backend menghitung `netBalanceIdr` user pada seluruh grup aktif.
- Jika terdapat grup dengan `netBalanceIdr !== 0`, permintaan **wajib ditolak (`409 Conflict` / `UnsettledGroupBalance`)** disertai rincian grup yang belum lunas.
- Jika seluruh saldo grup tepat `Rp0`, transaksi database atomik menganonimkan keanggotaan grup historis (`display_name = 'Mantan Anggota'`, `is_active = false`, `user_id = null`, `is_guest = true`), memindahkan atau membersihkan kepemilikan grup, lalu menghapus data privat (`goals`, `bills`, `budgets`, `transactions`, `wallets`, `categories`) dan akun `users`.

## 9. Patungan Berbasis Item (`transaction_items`) & Item Khusus Peserta (v2.1)

Pada transaksi `group_split` yang menyertakan daftar `items` (baik hasil scan struk Apple Vision maupun input manual), setiap item dapat ditandai sebagai **Patungan Bersama** (`assigned_member_id = null`) atau **Khusus 1 Peserta** (`assigned_member_id != null`):

1. **Alokasi Item Khusus (`assignedItems`)**:
   - Setiap item dengan `assigned_member_id != null` dibebankan 100% (`subtotal_idr`) langsung kepada anggota tersebut dan **tidak ikut dibagi** ke peserta lainnya.
2. **Alokasi Dana Patungan Bersama (`sharedPoolIdr`)**:
   - `assignedSumIdr = sum(item.subtotal_idr where item.assigned_member_id != null)` (wajib memenuhi `0 <= assignedSumIdr <= total_amount_idr`).
   - `sharedPoolIdr = total_amount_idr - assignedSumIdr`.
   - `sharedPoolIdr` dibagi rata ke seluruh peserta patungan terpilih (`count = participantMemberIds.length`) menggunakan bilangan bulat (`base = floor(sharedPoolIdr / count)`), dan sisa pembagian (`remainder = sharedPoolIdr - base * count`, yaitu Rp1–Rp(count-1)) dibebankan deterministik ke pentalang (`payer_member_id`, atau peserta pertama bila pentalang tidak termasuk).
3. **Invarian Zero-Sum**:
   - Porsi total setiap anggota = `equalShare(dari sharedPoolIdr) + sum(assignedItems milik anggota)`.
   - Total porsi seluruh peserta **wajib tepat 100% sama dengan `total_amount_idr`**.
   - `transactions.personal_share_idr` mencatat total porsi milik pentalang sendiri (bagian patungan bersama + item khusus milik pentalang bila ada). Hanya peserta selain pentalang dengan porsi `> 0` yang menghasilkan baris utang aktif (`expense_splits` berstatus `unpaid`).
   - Seluruh penyisipan `transactions`, `transaction_items`, `expense_splits`, serta pemotongan saldo dompet pentalang berjalan dalam satu `db.transaction` (ACID).

## 10. Penghapusan Transaksi & Pembalikan Saldo ACID (`DELETE /api/v1/transactions/:id`)

Penghapusan catatan transaksi dilakukan dengan *soft-delete* (`transactions.deleted_at = NOW()`) serta pembalikan seluruh dampak saldo, utang/piutang, tagihan rutin, dan progres tabungan secara atomik dalam satu `db.transaction`:

1. **Otorisasi & Validasi Pra-Syarat**:
   - Hanya transaksi dengan `deleted_at IS NULL` yang dapat dihapus (`404` jika tidak ditemukan).
   - Diizinkan hanya untuk pemilik transaksi (`transactions.user_id === userId`) **atau** anggota aktif ber-role `'admin'` pada grup terkait bila `group_id != null` (`403` jika bukan).
   - Transaksi tipe `settlement` tidak dapat dihapus melalui endpoint ini (`409 Conflict` — alur pelunasan dikelola melalui modul settlement).
   - Jika transaksi memiliki baris `expense_splits` dengan `paid_amount_idr > 0` atau `status !== 'unpaid'`, penghapusan **ditolak dengan `409 Conflict`** (`"Transaksi patungan sudah memiliki pelunasan dan tidak dapat dihapus"`). Jika seluruh split masih `unpaid` (`paid_amount_idr == 0`), seluruh `expense_splits` (dan `transaction_items`) milik transaksi tersebut dihapus.
2. **Pembalikan Saldo Dompet (Int64 / BIGINT)**:
   - `expense` / `group_split`: tambahkan kembali `total_amount_idr` ke `wallets.balance_idr` pada `wallet_id`.
   - `income`: kurangi `total_amount_idr` dari `wallets.balance_idr` pada `wallet_id`.
   - `transfer`: tambahkan kembali `total_amount_idr` ke `wallet_id` (dompet asal) dan kurangi `total_amount_idr` dari `to_wallet_id` (dompet tujuan).
3. **Pemulihan Relasi Opsional**:
   - **`bill_payments`**: jika ada baris dengan `transaction_id = tx.id`, hapus baris tersebut agar tagihan bulan bersangkutan otomatis kembali ke status belum lunas (`unpaid` / `overdue`).
   - **`goal_contributions`**: jika ada kontribusi dengan `transaction_id = tx.id`, hapus kontribusi tersebut dan kurangi `financial_goals.current_amount_idr = MAX(0, current_amount_idr - amount_idr)`; jika `target_amount_idr > 0` dan `current_amount_idr < target_amount_idr` sementara `status === 'completed'`, turunkan status kembali menjadi `'in_progress'` (atau `'not_started'` bila `current_amount_idr === 0`).
4. **Filter Konsisten**: Seluruh query pembacaan (`/transactions`, `/dashboard/summary`, `/budgets`, `/analytics/monthly`, `/groups/:id/balances`, `/transactions/:id`) wajib memfilter `transactions.deleted_at IS NULL`.


