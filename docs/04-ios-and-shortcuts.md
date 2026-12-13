# 04 — Konvensi iOS, SwiftUI, Keychain & On-Device Vision OCR

Panduan wajib untuk seluruh pengembangan di `ios/KosFlow/`.

## 1. Konvensi SwiftUI & Arsitektur iOS

- **Target minimum:** iOS `17.0+`, Swift `6.0` (strict concurrency), native SwiftUI tanpa framework cross-platform.
- **Pola arsitektur:** **MVVM** dengan `@Observable` dan `@MainActor` untuk seluruh ViewModel (`SessionViewModel`, `AuthViewModel`, `DashboardViewModel`, `TransactionsViewModel`, `WalletsViewModel`, `GroupsViewModel`, `GroupDetailViewModel`).
- **Apple HIG & Aksesibilitas:**
  - Navigasi utama menggunakan `FloatingPillTabBar` dengan **4 tab tetap**: **Beranda**, **Dompet**, **Grup Kos**, **Profil** (jangan menambah tab ke-5).
  - Wajib mendukung **Light Mode & Dark Mode otomatis** melalui token `KosFlowColors` di `ios/KosFlow/Core/DesignSystem/KosFlowTheme.swift`.
  - Seluruh layar dan modal sheet mengikuti *Soft Tactile Minimalism* (`DESIGN.md`) menggunakan `KosFlowSheetScaffold` (tanpa `Form {}` standar iOS).
  - Mendukung Dynamic Type dan pesan error berbahasa Indonesia yang jelas.
  - Format tampilan mata uang menggunakan `RupiahFormatter.string(from:hidden:)` dengan `.monospacedDigit()` tanpa desimal.
- **Kepatuhan App Store:**
  - Wajib menyediakan `SignInWithAppleButton` (`AuthenticationServices`) dan jalur penghapusan akun mandiri (sesuai SRS `REQ-AUTH-02` & `REQ-AUTH-05`).
  - Foto struk/bukti transfer yang diunggah ke cloud (jika fitur R2 aktif) wajib dikompresi di perangkat hingga `<= 500 KB`.

## 2. Keamanan Keychain

Implementasi acuan: `ios/KosFlow/Core/Security/KeychainManager.swift` & `ios/KosFlow/KosFlow.entitlements`.

- **Wajib simpan JWT di Apple Keychain** (`Security` framework) — **dilarang keras** menyimpan `accessToken` atau `refreshToken` di `UserDefaults`.
- `KeychainManager` mendukung `com.kosflow.shared` (`$(AppIdentifierPrefix)com.kosflow.shared`) dengan atribut `kSecAttrAccessibleAfterFirstUnlock` serta fallback non-access-group saat `errSecMissingEntitlement` terjadi pada build Simulator lokal tanpa provisioning profile.
- `UserDefaults` hanya boleh menyimpan preferensi non-sensitif seperti `kosflow_api_base_url`.

## 3. Networking & Ketahanan Koneksi (`APIClient.swift`)

- Semua DTO pada `ios/KosFlow/Core/Network/APIModels.swift` wajib memakai `Int64` untuk seluruh field `*Idr` dan conform ke `Codable, Sendable`.
- `APIClient` wajib menjaga:
  - `timeoutIntervalForRequest >= 15` detik (saat ini `20` detik) untuk menoleransi cold start Neon PostgreSQL.
  - Retry otomatis dengan backoff untuk error jaringan transien & HTTP `502`/`503`/`504`.
  - Injeksi otomatis `Authorization: Bearer <token>` dari `KeychainManager.shared`.
  - Injeksi `Idempotency-Key` yang konsisten antar-retry untuk setiap request `POST` dan `PATCH`.

## 4. Aturan OCR Struk (Multimodal AI + On-Device Vision Fallback)

Implementasi acuan: `ios/KosFlow/Core/OCR/ReceiptScanService.swift`, `ios/KosFlow/Core/OCR/ReceiptItemScanner.swift`, `ios/KosFlow/Core/OCR/TransferOCRParser.swift`, `QuickScanExpenseSheet.swift`, `GroupDetailView.swift` (`GroupSplitExpenseSheet`), `QuickVerifyOCRSheet` (`DashboardView.swift`), dan `SettlementSheetView.swift`.

### A. On-Device OCR Bukti Transfer (`TransferOCRParser.swift`)
- Wajib menggunakan Apple `Vision` (`VNRecognizeTextRequest`) dengan:
  - `recognitionLevel = .accurate`
  - `usesLanguageCorrection = true`
  - `recognitionLanguages = ["id-ID", "en-US"]`
- Pemrosesan bukti transfer pelunasan (`QuickVerifyOCRSheet` & `SettlementSheetView`) tetap dilakukan **100% lokal di perangkat** tanpa mengirim gambar ke AI eksternal.
- Parsing nominal harus menangani variasi format transfer bank & e-wallet Indonesia (BCA, Mandiri, BRI, BNI, GoPay, OVO, DANA, ShopeePay, QRIS — mis. `Rp 150.000`, `Rp150.000,00`, `IDR 1,250,000.00`, `150.000,-`) dan menghasilkan `Int64` + `rawSnippet`.

### B. Hybrid Multimodal AI + Graceful Fallback untuk Struk (`ReceiptScanService.swift`)
- Digunakan pada **Scan Pengeluaran Pribadi** (`QuickScanExpenseSheet`) dan **Catat Patungan** (`GroupSplitExpenseSheet` & `DashboardQuickSplitSheet`):
  1. **Normalisasi & Kompresi di Perangkat:** Perbaiki orientasi `UIImage`, resize sisi terpanjang maks `1280px`, dan kompres JPEG (`quality 0.72`, target `<= 350 KB`).
  2. **Primary AI Parser (`POST /api/v1/ocr/parse-receipt`):** Kirim gambar terkompresi *in-memory* beserta daftar kategori ke backend (`timeout 8 detik`, tanpa retry panjang). Gambar tidak disimpan permanen oleh backend.
  3. **Graceful Local Fallback:** Jika perangkat offline, timeout, atau backend merespons `429`/`503`, `ReceiptScanService` otomatis jatuh kembali ke `ReceiptItemScanner` (Apple Vision lokal) secara transparan sehingga pengguna tetap memperoleh hasil tanpa error gagal pindai.
  4. **Aturan Integritas Form:** Harga tiap item wajib murni sesuai struk (diskon/ongkir direfleksikan di `totalAmountIdr` dan `Ringkasan Struk`), dan kolom **Catatan / Keterangan** wajib tetap kosong (`""`) untuk diisi sendiri oleh pengguna.

### C. Alur Verifikasi Bukti Transfer In-App (`QuickVerifyOCRSheet` & `SettlementSheetView`)
- Pengguna memilih screenshot/foto bukti transfer secara manual melalui `PhotosPicker` (Galeri) atau Kamera di dalam aplikasi (`QuickVerifyOCRSheet` dari Beranda maupun form `SettlementSheetView` di Grup).
- Alur wajib:
  1. Ekstrak nominal via `TransferOCRParser.parse(imageData:)`.
  2. Pada `QuickVerifyOCRSheet`, panggil `GET /api/v1/settlements/match-candidates`, verifikasi `candidate.viewerRole == .creditor`, lalu tunggu pengguna menekan **Konfirmasi** sebelum memanggil `PATCH /api/v1/settlements/:id/confirm`.
  3. Pada `SettlementSheetView`, nominal hasil OCR mengisi input nominal pelunasan untuk ditinjau dan dikirim oleh pengguna.

## 5. Perencanaan Anggaran 5-Bucket, Analitik & Pengingat Tagihan H-1 (v1.2)

- **Akses dari Beranda (tanpa tab ke-5):**
  - Kartu **Beban Pribadi Bulan Ini** di `DashboardView` menampilkan ringkasan anggaran bulanan + badge status (`Sesuai Rencana` / `Melebihi Batas`) dan dapat diketuk untuk membuka `BudgetAnalyticsView`.
  - Strip **Tagihan Terdekat** di `DashboardView` menampilkan maksimal 3 tagihan aktif yang belum lunas bulan ini dengan tombol 1-tap `Bayar` (`PayBillSheet`) dan tautan `Kelola Semua` menuju `BillsTrackerView`.
- **Notifikasi Lokal H-1 (`BillNotificationManager.swift`):**
  - Menggunakan `UNUserNotificationCenter` (`UserNotifications` framework).
  - Menjadwalkan pengingat lokal pada **H-1** (`dueDay - 1` atau tanggal terakhir bulan sebelumnya jika `dueDay == 1`, diselesaikan secara deterministik terhadap kalender lokal) pukul **09:00** waktu lokal untuk setiap `recurring_bills` aktif yang statusnya belum `paid` pada bulan berjalan (`kosflow-bill-<billId>-<monthKey>`).
  - Begitu tagihan berstatus `paid` (atau dihapus/dinonaktifkan), pengingat untuk `(billId, monthKey)` tersebut otomatis dibatalkan (`removePendingNotificationRequests`).

## 6. Tabungan, Investasi & Financial Goal Tracker (v1.3)

- **Akses Navigasi (tetap 4 tab):**
  - Kartu akses cepat **Tabungan & Target** di tab **Dompet** (`WalletsView.swift`) dan tautan langsung dari pos Tabungan di `BudgetAnalyticsView.swift` membuka `GoalsTrackerView`.
- **Alur Layar & Sheet:**
  - `GoalsTrackerView`: ringkasan akumulasi tabungan & progres alokasi `savings` bulan ini (`StripedProgressBar`), filter chip Area Kehidupan/Status, kartu target dengan sisa hari ke deadline dan aksi cepat **Setor Dana**.
  - `GoalDetailView`: ringkasan progres nominal (`Rp terkumpul / Rp target`), badge *Reward*, CTA **Setor Dana**, checklist langkah interaktif (`goal_steps` dengan haptic toggle + tambah/hapus), dan riwayat setoran terbaru.
  - `GoalFormSheet` & `ContributeGoalSheet` dibangun dengan `KosFlowSheetScaffold`, `KosFlowHeroAmountCard`, dan `KosFlowWalletChipSelector` (tanpa `Form {}` standar iOS).

## 7. Cache Offline `SwiftData`, Upload R2, Hapus Akun & Biometric Lock (v2.0)

- **Offline Read Cache (`OfflineCacheStore.swift`)**:
  - Menggunakan `SwiftData` (`@Model CachedSnapshot`) untuk menyimpan snapshot JSON terakhir per kunci (`dashboard`, `wallets`, `transactions`, `budgets:<month>`, `bills:<month>`, `goals:<month>`).
  - Saat layar dibuka, ViewModel memuat cache lokal lebih dulu agar UI tampil `< 1 detik`, lalu menyegarkan dari API di background.
  - Jika jaringan gagal sementara cache tersedia, layar tetap menampilkan data terakhir disertai banner halus `"Mode Offline — Menampilkan data terakhir"`.
- **Pengaturan & Edit Profil (`ProfileView.swift`, `EditProfileSheet`, `ChangePasswordSheet`)**:
  - **Edit Informasi Profil (`EditProfileSheet`)**: Dibuka dengan mengetuk Kartu Akun paling atas di Tab Profil. Mendukung ubah/hapus foto profil (`PhotosPicker` & kamera jika tersedia; resize ke `256x256px` JPEG `<= 100 KB`, unggah ke R2 atau fallback otomatis ke `data:image/jpeg;base64,...`), edit **Nama Tampilan**, edit **Nomor WhatsApp (Opsional)** (`phoneNumber`), dan tampilan read-only Email berstatus `"Terhubung"`.
  - **Avatar Profil (`KosFlowAvatarBadge`)**: Mendukung rendering foto dari URL `https://...` maupun `data:image/...;base64,...` dengan fallback inisial di Beranda, Kartu Akun Profil, dan Daftar Anggota/Saldo di `GroupDetailView`.
  - **Ubah Kata Sandi (`ChangePasswordSheet`)**: Baris `"Ubah Kata Sandi"` (`key.fill`) di grup **Privasi & Keamanan** (hanya tampil jika `session.hasPassword == true`), memanggil `POST /api/v1/auth/change-password`.
  - **Tanggal Awal Siklus Anggaran (Gajian):** Picker `1..28` yang tersinkron ke `PATCH /api/v1/auth/me` (`paydayDay`) dan memicu refresh Beranda/Anggaran.
  - **Kunci Biometrik (`BiometricLockManager.swift`):** Memakai `LocalAuthentication` (`LAContext`) + `NSFaceIDUsageDescription` di `Info.plist`; mengunci tampilan saat app kembali dari background bila aktif.
  - **Hapus Akun (`DeleteAccountSheet`):** Konfirmasi 2-langkah memanggil `DELETE /api/v1/auth/account`, menampilkan rincian grup jika server menolak (`409`), atau membersihkan `KeychainManager` dan `OfflineCacheStore` saat sukses.
- **Kompresi & Upload Bukti (`ImageUploadService.swift`):**
  - Mengompresi gambar ke JPEG `<= 500 KB` (`512.000` bytes) di sisi perangkat sebelum meminta `POST /api/v1/uploads/presign` dan mengunggah ke R2 (dengan fallback aman bila R2 belum aktif).

## 8. Scanner Struk Itemized, Detail Patungan & Bayar Utang 1-Tap (v2.1)

- **Scanner Struk Itemized (`ReceiptScanService.swift` + `ReceiptItemScanner.swift`):**
  - `ReceiptScanService` memprioritaskan ekstraksi Multimodal Gemini Flash via `POST /api/v1/ocr/parse-receipt` (timeout `8 detik`), dan otomatis *fallback* ke `ReceiptItemScanner` (Apple Vision `VNRecognizeTextRequest` + *bounding box Y-coordinate clustering*) saat offline, timeout, `429`, atau `503`.
  - Menyaring baris ringkasan non-barang (`SUBTOTAL`, `TOTAL`, `PPN`, `TAX`, `TUNAI`, `CASH`, `KEMBALI`, `CHANGE`, `DISKON`, `ONGKIR`, `BIAYA LAYANAN`), menjaga harga barang **murni sesuai struk**, membiarkan kolom **Catatan / Keterangan** kosong (`""`), dan menampilkan blok **Ringkasan Struk** (`Subtotal Barang` → `Diskon / Biaya Tambahan` → `Total Dibayar`) serta pill per item (**Patungan Bersama** vs **Khusus: \<Nama\>**) yang memperbarui *Live Preview Strip* secara real-time.
- **Layar Detail Transaksi Patungan (`SplitTransactionDetailView.swift`):**
  - Dibuka dari baris transaksi patungan di `GroupDetailView` maupun `TransactionsView` melalui `GET /api/v1/transactions/:id`.
  - Menampilkan thumbnail foto struk (ketuk untuk *fullscreen zoom viewer*), kartu rincian barang dengan badge kepemilikan item, kartu pembagian porsi tiap anggota + status lunas, serta tombol CTA **"Bayar Bagian Saya"** bila user yang login masih memiliki utang.
- **Alur Bayar Utang 1-Tap:**
  - Kartu inset **Utang Aktif** di `DashboardView` dapat diketuk untuk membuka `ActiveDebtsSheet` (daftar utang aktif lintas grup + tombol **"Bayar"**).
  - Baris transfer milik user pada kartu **Ringkasan Transfer (Debt Simplification)** di `GroupDetailView` menampilkan tombol **"Bayar"** langsung.
  - Membuka `SettlementSheetView` dalam keadaan terisi otomatis (*pre-filled* penerima kreditur & nominal utang pas) disertai kartu **Rekening Tujuan Pentalang** dan tombol **Salin 1-Tap**.

## 9. Stacked Tactile Wallet, Katalog Bank Indonesia & Nomor Kartu (v2.2)

- **Stacked Wallet Pocket (`StackedWalletPocketView.swift` & `WalletsView.swift`):**
  - Kartu-kartu aktif ditampilkan bertumpuk secara vertikal di belakang satu kantong kulit hitam matte (`WalletPocketShape`), dengan kartu terpilih di depan dan kartu lainnya mengintip bertingkat di belakang.
  - Mengetuk kartu belakang memicu animasi `.spring` halus untuk menukar posisi kartu aktif, memperbarui nominal saldo di kantong depan (`.numericText()`), dan memuat mutasi dompet terpilih.
- **Katalog Brand Indonesia & Nomor Kartu (`WalletBrandCatalog.swift`):**
  - Pada `WalletFormSheet`, tipe **Bank** menyediakan pemilih 16 bank umum Indonesia (BCA, Mandiri, BRI, BNI, BSI, CIMB Niaga, Bank Jago, SeaBank, blu, Jenius, Permata, Danamon, OCBC, Mega, Neo, Allo) beserta `"Bank Lainnya"`, dan tipe **E-Wallet** menyediakan GoPay, OVO, DANA, ShopeePay, LinkAja beserta `"E-Wallet Lainnya"`, lengkap dengan emblem logo & warna kartu khas.
  - Mendukung input opsional **Nomor Kartu** (auto-format 4 digit, disimpan di `wallets.card_number`), serta otomatis ter-mask (`•••• •••• •••• XXXX`) saat `isBalanceHidden` aktif.
- **Arsip & Pemulihan Dompet (`ArchivedWalletsSheet`):**
  - Pengguna dapat mengarsipkan dompet aktif lewat aksi cepat **Arsipkan** (riwayat transaksi dan saldo tetap terjaga di database, sementara saldo dompet terarsip dikecualikan dari Total Saldo aktif).
  - Tombol arsip di header `WalletsView` maupun tautan di `AllWalletCardsSheet` membuka `ArchivedWalletsSheet` untuk melihat dompet terarsip dan memulihkannya kembali (`isArchived: false`) dalam 1 ketukan.

## 10. QR Code Undang & Gabung Grup Kos (v2.3)

- **Deep Link & Parser (`GroupQRHelper.swift`, `Info.plist`):**
  - URL scheme `kosflow://` didaftarkan pada `CFBundleURLTypes` (`Info.plist`), dengan format payload QR `kosflow://join?code=<6_CHAR>`.
  - Generator memakai `CoreImage` (`CIFilter.qrCodeGenerator()`, `correctionLevel = "M"`) dengan rendering tajam tanpa interpolasi blur; parser `parseInviteCode(from:)` mendukung `kosflow://join?code=XXXXXX`, URL web dengan query `?code=XXXXXX`, dan kode 6 karakter alfanumerik mentah (`^[A-Za-z0-9]{6}$`), serta menolak QR asing (misal QRIS).
  - Deteksi gambar dari galeri memakai `CIDetector(ofType: CIDetectorTypeQRCode)`.
- **Sisi Pengundang (`GroupInviteQRSheet.swift`):**
  - Dapat dibuka dari tombol ikon QR di kartu `GroupsView`, pill kode undangan di `GroupDetailView`, maupun menu kanan atas `GroupDetailView`.
  - Menampilkan kartu QR putih solid (`#FFFFFF`) kontras tinggi (tetap putih di Dark Mode) dengan kode 6 karakter, tombol **Bagikan Gambar QR** (`ImageRenderer` + `ShareLink`), dan tombol **Salin Kode**.
- **Sisi Penerima (`QRCodeScannerView.swift`, `JoinGroupSheet`, `KosFlowApp.swift`):**
  - Scanner kamera native berbasis `AVCaptureSession` + tombol torch dan `PhotosPicker` **Pilih dari Galeri**, dilengkapi fallback ramah untuk Simulator atau kondisi izin kamera ditolak.
  - `.onOpenURL` di root `KosFlowApp` otomatis mengarahkan deep link `kosflow://join?code=...` ke tab **Grup Kos** dan membuka `JoinGroupSheet` dengan kode terisi otomatis.

## 11. Kelola Anggota & Hapus Grup oleh Admin (v2.5)

- **Sheet `ManageGroupMembersSheet` (`GroupDetailView.swift`, berbasis `KosFlowSheetScaffold`):**
  - Dapat dibuka Admin dari menu `ellipsis` (**Kelola Anggota**) maupun tautan `"Kelola"` di header seksi **Saldo Anggota**.
  - Mengelompokkan anggota menjadi **Menunggu Persetujuan** (jika ada), **Anggota Aktif**, dan **Tidak Aktif / Keluar**, menampilkan `KosFlowAvatarBadge`, badge peran (`Admin` / `Guest` / `Nonaktif`), saldo bersih `.monospacedDigit()`, serta aksi hapus (`trash`) dengan konfirmasi sebelum memanggil `DELETE /api/v1/groups/:id/members/:memberId`.
- **Hapus Grup oleh Admin (`GroupDetailView.swift`):**
  - Opsi destruktif **"Hapus Grup"** tampil di menu `ellipsis` khusus Admin grup dengan dialog konfirmasi yang menjelaskan syarat saldo `Rp0`.
  - Setelah `DELETE /api/v1/groups/:id` berhasil, `GroupDetailView` otomatis kembali ke `GroupsView`, me-refresh daftar grup & Beranda, serta memicu toast `KosFlowFeedbackCenter.showSuccess(...)`.

