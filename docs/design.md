# KosFlow UI/UX Design System (`docs/design.md`)

Dokumen ini menjadi acuan visual dan interaksi tunggal bagi pengembangan antarmuka iOS Native (**SwiftUI**, iOS 17+) aplikasi **KosFlow**. Seluruh token warna, tipografi, komponen, dan tata letak diadaptasi dari referensi desain *Soft Tactile Minimalism* agar konsisten di seluruh layar.

## 1. Filosofi Visual & Arah Desain

* **Soft Tactile Minimalism**: Kanvas terang ultra-bersih (`#F4F4F6`) dipadukan dengan kartu putih melayang (*elevated cards*) beradius besar (`20pt–28pt`) dan bayangan sangat halus, sehingga angka keuangan dan status patungan langsung menonjol tanpa gangguan visual.
* **High-Contrast Dark Anchors**: Elemen jangkar utama — yaitu **Tactile Wallet Card** dan **Floating Pill Tab Bar** — menggunakan permukaan gelap *matte obsidian* (`#18181B`–`#242429`) dengan detail garis jahitan/bevel halus agar memberi kesan modern dan premium.
* **Single Vibrant Accent**: Warna aksen utama hanya satu (**iOS Cobalt Blue `#0A84FF`**) untuk progres bar, tautan aksi, dan status pelunasan berhasil, sehingga warna merah (`#EF4444`) benar-benar fokus pada notifikasi/utang mendesak dan hijau (`#10B981`) untuk pemasukan/piutang masuk.
* **Clarity for Rupiah**: Seluruh angka nominal Rupiah (misal `Rp1.250.000`) wajib menggunakan `.monospacedDigit()` (*tabular figures*) agar sejajar rapi secara vertikal dan tidak bergeser saat angka diperbarui.

## 2. Design Tokens

### 2.1 Palet Warna (Light & Dark Mode Adaptive)

| Token | Light Mode | Dark Mode | Penggunaan |
| :--- | :--- | :--- | :--- |
| `bgCanvas` | `#F4F4F6` | `#0C0C0E` | Latar belakang utama layar |
| `bgCard` | `#FFFFFF` | `#1C1C1E` | Kartu konten, form, dan daftar riwayat |
| `bgInset` | `#F6F6F8` | `#26262A` | Sub-kartu statistik (*inset tiles*) & *footer strip* kartu |
| `surfaceDarkStart` | `#1F1F24` | `#222228` | Gradasi atas Tactile Hero Card & Floating Dock |
| `surfaceDarkEnd` | `#141418` | `#16161A` | Gradasi bawah Tactile Hero Card & Floating Dock |
| `accentPrimary` | `#0A84FF` | `#0A84FF` | Progress bar, tombol primer, teks status *Lunas* & CTA |
| `semanticSuccess` | `#10B981` | `#34D399` | Pemasukan & nominal piutang masuk |
| `semanticDanger` | `#EF4444` | `#F87171` | Badge notifikasi, pengeluaran besar, & status ditolak |
| `semanticWarning` | `#F59E0B` | `#FBBF24` | Status pelunasan *Menunggu Konfirmasi* (`Pending`) |
| `textPrimary` | `#111113` | `#F5F5F7` | Nominal utama, judul layar, dan nama transaksi |
| `textSecondary` | `#6E6E73` | `#A1A1A6` | Label pendukung, tanggal, dan nama grup |
| `textTertiary` | `#98989D` | `#6E6E73` | Jam transaksi, placeholder, dan teks catatan minor |
| `borderSubtle` | `rgba(0,0,0,0.05)` | `rgba(255,255,255,0.08)` | Garis pemisah tipis dan *stroke* kartu |

### 2.2 Tipografi (SF Pro Native + Dynamic Type)

| Gaya | Ukuran & Bobot | Modifier Wajib | Penggunaan |
| :--- | :--- | :--- | :--- |
| `heroAmount` | `32pt Bold` | `.monospacedDigit()` | Total Saldo Dompet di kartu ringkasan utama |
| `cardStatAmount` | `18pt Bold` | `.monospacedDigit()` | Nominal di 2 sub-kartu (Piutang & Utang) |
| `sectionTitle` | `18pt Semibold` | — | Judul seksi (*Riwayat Patungan*, *Transaksi*, *Beban Bulanan*) |
| `rowTitle` | `15pt Semibold` | `.lineLimit(1)` | Nama transaksi, dompet, atau anggota kos |
| `rowAmount` | `15pt Semibold` | `.monospacedDigit()` | Nominal di sisi kanan baris daftar |
| `bodyCaption` | `13pt Regular` | — | Tanggal, keterangan grup, label tombol aksi |
| `microLabel` | `11pt Medium` | — | Jam transaksi, badge status, dan teks *footer strip* |

### 2.3 Spacing, Radius & Elevation

* **Horizontal Screen Padding**: `20pt` konsisten di seluruh layar.
* **Section Spacing**: `20pt` antar seksi; `12pt` antar kartu dalam satu daftar.
* **Corner Radius**:
  * Kartu utama & Hero Wallet Card: `24pt`–`28pt` (`.continuous`)
  * Sub-kartu statistik (*inset tiles*) & tombol aksi cepat: `16pt` (`.continuous`)
  * Floating Pill Tab Bar: `Capsule()` (radius penuh)
* **Shadow (Light Mode)**: `Color.black.opacity(0.04)`, `radius: 12`, `y: 4` (sangat tipis agar tetap bersih; di Dark Mode diganti `stroke` `borderSubtle` `1pt`).

## 3. Komponen Utama (Component Specs)

### 3.1 Top Navigation Header

* Kiri: Avatar profil bulat (`40pt`) yang membuka profil / pengaturan rekening.
* Kanan: Dua tombol ikon bulat putih elevated (`40pt`):
  1. Ikon **Shortcuts / Quick Log** (`bolt.fill` atau `qrcode.viewfinder`) untuk aksi cepat / verifikasi bukti transfer.
  2. Ikon **Notifikasi** (`bell.fill`) dengan *red badge counter* (`#EF4444`) menampilkan jumlah pelunasan `Pending` yang menunggu konfirmasi.

### 3.2 Tactile Hero Wallet Card (Layar Dompet / Beranda)

* Kartu gelap *matte* (`surfaceDarkStart` → `surfaceDarkEnd`, radius `26pt`) dengan siluet saku dompet (*wallet pocket curve*) dan garis jahitan tipis putus-putus (`strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))`) beropasitas `0.14`.
* Menampilkan nama dompet default (misal `Mandiri • Default`), tipe dompet, dan saldo utama lengkap dengan tombol *eye toggle* (`eye` / `eye.slash`) untuk menyembunyikan saldo saat di tempat umum.

### 3.3 Balance Summary Card + 2 Inset Stat Tiles (Layar Beranda)

* Kartu putih besar (`bgCard`, radius `26pt`, padding `20pt`):
  * Label kecil `"Total Saldo Dompet"` + nominal `heroAmount` (`Rp...`) + tombol bulat *eye toggle* di sisi kanan.
  * Di bawahnya terdapat 2 kartu *inset* (`bgInset`, radius `16pt`) berdampingan sama lebar:
    * Kiri: **Piutang Talangan** (uang yang akan kembali dari anak kos).
    * Kanan: **Utang Aktif** (uang yang perlu dibayar ke anak kos).

### 3.4 Three-Column Quick Action Bar

* Tiga kartu tombol putih sejajar (`bgCard`, radius `18pt`, tinggi `76pt`) dengan ikon `20pt` di atas dan label `12pt Medium` di bawah:
  * **Catat** (`plus.circle.fill`) — Buka sheet transaksi cepat.
  * **Patungan** (`person.2.fill`) — Langsung buka form pengeluaran talangan grup.
  * **Tagih WA** (`square.and.arrow.up`) — Buka Share Sheet ringkasan tagihan grup kos.

### 3.5 Striped Progress Card (Beban Pribadi Bulanan)

* Diadaptasi dari komponen *Card Limits* pada referensi:
  * Judul `"Beban Pribadi Bulan Ini"` (hanya menghitung `personalShareIdr`, tidak terdistorsi uang talangan).
  * Track progres bergaris miring (*diagonal hatched pattern*) dengan *fill* kapsul biru (`accentPrimary`) dan tombol lingkaran penanda di ujungnya.
  * Baris teks bawah: `"Terpakai"` di kiri dan `"Rp850.000 / Rp2.000.000"` di kanan, diikuti baris aksi `"Atur batas bulanan →"`.

### 3.6 Transaction Row & Split History Card

* **Gaya 1 — Grouped Transaction List (Transaksi Pribadi)**:
  * Header tanggal tipis dengan garis horizontal (`Hari Ini`, `Kemarin`).
  * Baris bersih berisi ikon kategori bulat (`40pt`), judul & tanggal di kiri, serta nominal (`rowAmount`) & jam di kanan.
* **Gaya 2 — Rich Status Card (Riwayat Patungan & Pelunasan)**:
  * Kartu putih `20pt` berisi ikon/avatar di kiri, nama pengeluaran/anggota, nominal kanan atas, dan tanggal.
  * Di bagian bawah kartu terdapat *footer strip* (`bgInset`) berisi info grup di kiri (misal `"Kos Melati • Bagi 3"`) dan teks status berwarna di kanan (`"Lunas"` biru, `"Menunggu Konfirmasi"` kuning, atau CTA `"Bayar Sekarang"` biru).

### 3.7 Floating Dark Pill Tab Bar

* Menggantikan `TabView` standar dengan *floating dock* berbentuk `Capsule()` gelap (`#18181B`), padding horizontal `10pt`, tinggi `62pt`, melayang `12pt` di atas *safe area* bawah.
* Berisi 4 tab: **Beranda** (`house.fill`), **Dompet** (`wallet.bifold.fill`), **Grup Kos** (`person.3.fill`), dan **Profil** (`person.crop.circle.fill`).
* Tab yang sedang aktif melebar menjadi kapsul abu-abu terang (`rgba(255,255,255,0.16)`) menampilkan **ikon + label teks** secara bersamaan dengan animasi `spring(response: 0.32, dampingFraction: 0.78)`; tab tidak aktif hanya menampilkan ikon.
* Seluruh `ScrollView` wajib memiliki `.safeAreaInset(edge: .bottom)` atau `bottomPadding` minimal `96pt` agar konten terbawah tidak pernah tertutup *floating dock*.

## 4. Pemetaan 4 Layar Utama KosFlow

1. **Tab 1 — Beranda (`DashboardView`)**:
   * Top Bar (Avatar + Shortcut Quick Verify + Notifikasi Pending).
   * Balance Summary Card (Total Saldo + 2 Inset Tiles: Piutang Talangan & Utang Aktif).
   * Three-Column Quick Action Bar (Catat, Patungan, Tagih WA).
   * Striped Progress Card (Beban Pribadi Bulan Ini dengan status `Sesuai Rencana` / `Melebihi Batas` yang membuka `BudgetAnalyticsView`).
   * Strip **Tagihan Terdekat** (maksimal 3 tagihan belum lunas terdekat bulan ini dengan tombol cepat `Bayar` dan tautan `Kelola Semua` ke `BillsTrackerView`).
   * Daftar Transaksi Terbaru (dikelompokkan `Hari Ini` / `Kemarin`).
2. **Tab 2 — Dompet (`WalletsView`)**:
   * **Stacked Tactile Wallet Pocket** dengan tumpukan kartu bank/e-wallet/tunai berwarna khas & logo brand Indonesia yang terselip di dalam kantong kulit hitam matte (ketuk kartu belakang untuk animasi tukar kartu).
   * Quick Action Bar khusus dompet (`+ Dompet`, `Transfer` jika `>= 2` dompet aktif, `Arsipkan`) serta tombol **Edit** di header mutasi.
   * Riwayat mutasi khusus dompet yang sedang terpilih.
3. **Tab 3 — Grup Kos (`GroupsView` & `GroupDetailView`)**:
   * Kartu ringkasan grup aktif dengan kode undangan 6 karakter (tombol salin 1-tap) & tombol `+ Gabung / Buat Grup`.
   * Di dalam `GroupDetailView`: kartu **Debt Simplification** ("Siapa bayar siapa paling ringkas") + daftar **Rich Status Cards** untuk patungan & pelunasan `Pending` (dengan aksi Konfirmasi / Tolak).
4. **Tab 4 — Profil (`ProfileView`)**:
   * Info akun & kartu **Rekening Tujuan Transfer** (otomatis terlampir saat *Share WA*).
   * Kartu **Tanggal Awal Siklus Anggaran (Gajian)** (1–28), **Keamanan Biometrik** (Face ID / Touch ID), dan tombol **Hapus Akun** (`DeleteAccountSheet`).
   * Preferensi tampilan (Hide Balance default) & tombol Keluar.

### 4.1 Layar Turunan v1.2 & v1.3 (Tanpa Tab Tambahan)

1. **Perencanaan & Analitik (`BudgetAnalyticsView`)**:
   * Pemilih bulan (`YYYY-MM`), kartu **Ringkasan Arus Kas 5-Bucket** (Rollover Saldo Awal + 5 bucket *Expected vs Actual* dengan `StripedProgressBar`), sheet atur target anggaran per kategori (`EditCategoryBudgetSheet`), serta seksi **Pengeluaran Terbesar (Top Spending Categories)** berbasis `personalShareIdr` dan proporsi persentase.
2. **Tagihan & Cicilan (`BillsTrackerView`)**:
   * Daftar tagihan rutin (`Tagihan` & `Hutang/Cicilan`) dengan badge tanggal jatuh tempo, pill status (`Lunas` biru, `Belum Lunas` netral, `Terlambat` merah), aksi 1-tap **Bayar** (`PayBillSheet`), dan sheet tambah/edit tagihan (`RecurringBillFormSheet`).
3. **Tabungan & Target (`GoalsTrackerView` & `GoalDetailView`)** — diakses dari tab **Dompet** dan seksi Tabungan di `BudgetAnalyticsView`:
   * Kartu **Akumulasi Tabungan & Investasi** (`.kosFlowCard(radius: 26)`) dengan total terkumpul dan `StripedProgressBar` alokasi pos `savings` bulan ini.
   * Filter chip Area Kehidupan (`Semua`, `Keuangan`, `Karier`, `Gaya Hidup`, `Pendidikan`, `Kesehatan`) atau Status, kartu target (`20pt`) dengan sisa hari deadline & tombol **Setor Dana**.
   * Di `GoalDetailView`: progres nominal, badge *Reward*, checklist langkah interaktif, riwayat setoran, serta modal `GoalFormSheet` & `ContributeGoalSheet` berbasis `KosFlowSheetScaffold`.

## 5. Aturan Interaksi & Aksesibilitas

* **Haptic Feedback**: Gunakan `UIImpactFeedbackGenerator(style: .light)` saat ganti tab pada *Floating Pill Tab Bar* dan `UINotificationFeedbackGenerator().notificationOccurred(.success)` saat transaksi, pembayaran tagihan, atau pelunasan berhasil disimpan.
* **Notifikasi Lokal H-1**: `BillNotificationManager` menjadwalkan pengingat lokal pukul 09:00 sehari sebelum jatuh tempo (`UNUserNotificationCenter`) untuk tagihan aktif yang belum lunas bulan ini dan membatalkannya otomatis setelah lunas.
* **Privacy Toggle**: State `isBalanceHidden` disimpan di `@AppStorage("isBalanceHidden")` sehingga menyembunyikan saldo (`Rp ••••••`) konsisten di seluruh layar.
* **Mode Offline & Biometric Lock**: Saat API gagal dan cache `SwiftData` tersedia, tampilkan banner halus `"Mode Offline — Menampilkan data terakhir"` (`semanticWarning` lembut di atas kartu) tanpa menghapus data di layar. Jika kunci biometrik aktif, tampilkan layar kunci Face ID / Touch ID di atas jendela aplikasi saat kembali dari background.
* **Loading & Empty States**: Gunakan *shimmer/skeleton* halus saat memuat data (termasuk saat *cold start* Neon) dan *empty state* dengan 1 tombol aksi jelas saat dompet, tagihan, atau grup masih kosong.
