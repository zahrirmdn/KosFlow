# 04 - KosFlow Web PWA (`web/`) & Deployment Vercel

Dokumen ini mendokumentasikan arsitektur, struktur modul, konfigurasi Progressive Web App (PWA), dan panduan deployment untuk klien web mobile-first **KosFlow** (`web/`).

## 1. Tujuan & Posisi dalam Monorepo

- `web/` adalah klien **Mobile-First Web PWA** (React + TypeScript strict + Vite + Tailwind CSS + `vite-plugin-pwa`) yang mengonsumsi langsung REST API produksi di `https://kosflow-backend-iota.vercel.app/api/v1`.
- Folder `ios/` tetap disimpan sebagai arsip tanpa perubahan, dan kontrak API (`docs/03-api-contract.md`) serta token desain (`DESIGN.md`) dipertahankan konsisten lintas platform.
- Tampilan penuh (*full-bleed*) pada perangkat mobile (termasuk iPhone *Add to Home Screen* dengan `env(safe-area-inset-*)`), serta terpusat rapi dalam bingkai `max-w-[430px]` pada layar desktop.

## 2. Struktur Folder `web/`

```text
web/
├── .env.example                # Contoh VITE_API_BASE_URL untuk lokal/produksi
├── index.html                  # Meta PWA iOS/Android, viewport-fit=cover, dan title
├── package.json                # Vite, React 19, TypeScript, Tailwind CSS, vite-plugin-pwa, qrcode, html5-qrcode
├── tsconfig.json / tsconfig.app.json / tsconfig.node.json
├── vite.config.ts              # Konfigurasi Vite + Tailwind v4 + VitePWA manifest
├── vercel.json                 # SPA rewrite agar deep link (/join?code=...) tidak 404
├── public/
│   └── icons/
│       ├── icon-192.png        # Ikon PWA 192x192
│       ├── icon-512.png        # Ikon PWA 512x512
│       └── apple-touch-icon.png# Ikon iOS Home Screen 180x180
└── src/
    ├── main.tsx                # Entry point + BrowserRouter + registrasi SW PWA
    ├── App.tsx                 # Routing auth, /join?code=..., dan shell 4 tab
    ├── index.css               # Design tokens (Light/Dark), anti-zoom iOS 16px input, safe-area
    ├── lib/
    │   ├── api.ts              # HTTP client (Bearer JWT, auto-refresh, retry GET, timeout 15s)
    │   ├── format.ts           # Formatter integer Rupiah & tanggal lokal Indonesia
    │   ├── cache.ts            # Offline read cache berbasis localStorage
    │   ├── institutions.ts     # Katalog 16 bank Indonesia, 5 e-wallet, dan tunai
    │   ├── imageCompress.ts    # Kompresor struk (<=350 KB) & avatar (<=256px, <=100 KB)
    │   ├── qr.ts               # Generator & parser QR undangan grup
    │   ├── ics.ts              # Generator pengingat kalender tagihan (.ics VALARM H-1 09:00)
    │   └── pinLock.ts          # Enkripsi PIN 6-digit lokal (SHA-256 + salt) & lock timeout 30s
    ├── stores/
    │   ├── authStore.ts        # Sesi token, profil/password/hapus akun, & pendingInviteCode
    │   ├── financeStore.ts     # State ringkasan, dompet, transaksi, anggaran, tagihan, target
    │   └── themeStore.ts       # Preferensi Light/Dark/System & toggle isBalanceHidden
    ├── components/ui/
    │   ├── AppShell.tsx        # Mobile frame (max-w-430px), safe-area, banner Mode Offline
    │   ├── FloatingPillTabBar.tsx # Dock 4 tab + tombol Scan Spotlight di tengah
    │   ├── BottomSheet.tsx     # Modal geser bawah dengan backdrop blur & sticky CTA
    │   ├── FeedbackOverlay.tsx # Kartu konfirmasi animatif + lencana scalloped seal
    │   ├── StripedProgressBar.tsx
    │   ├── AvatarBadge.tsx
    │   ├── SkeletonCard.tsx
    │   ├── EmptyStateCard.tsx
    │   └── ErrorBanner.tsx
    └── features/
        ├── auth/               # AuthPage (Welcome) & EmailAuthSheet (Masuk/Daftar)
        ├── home/               # Beranda, saldo bersih, & pintasan 1-tap ke Perencanaan
        ├── wallets/            # Stacked Tactile Wallet, detail dompet, CRUD & arsip/restore
        ├── transactions/       # Form & detail transaksi pribadi (pengeluaran/pemasukan/transfer)
        ├── scan/               # Scan Struk AI (Gemini Flash) & konversi ke patungan grup
        ├── groups/             # Grup kos, QR invite/scanner, patungan itemized, pelunasan 1-tap
        ├── planning/           # PlanningAnalyticsView (5-bucket budget & top spending)
        ├── bills/              # Tagihan & cicilan rutin, bayar ACID, & ekspor .ics
        ├── goals/              # Tabungan & target keuangan + checklist langkah + setor ACID
        ├── profile/            # Profil lengkap, siklus gajian, PIN 6-digit portal overlay, hapus akun
        └── tabs/               # MainLayout (4 tab + Scan Spotlight + PinLockOverlay)
```

## 3. Konfigurasi PWA & Ikon

`vite-plugin-pwa` menghasilkan `manifest.webmanifest` dengan konfigurasi:
- `name`: `"KosFlow"`
- `short_name`: `"KosFlow"`
- `display`: `"standalone"`
- `theme_color`: `"#F4F4F6"`
- `background_color`: `"#F4F4F6"`
- `icons`: `icon-192.png` (`192x192`), `icon-512.png` (`512x512`, `any` & `maskable`)

Pada `web/index.html`:
- `<meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />`
- `<meta name="apple-mobile-web-app-capable" content="yes" />`
- `<meta name="apple-mobile-web-app-status-bar-style" content="default" />`
- `<link rel="apple-touch-icon" href="/icons/apple-touch-icon.png" />`

## 4. Aturan Nominal, API Client & CORS

- **Integer IDR:** Seluruh nominal Rupiah wajib bilangan bulat (`number` integer aman, tanpa floating-point) dengan format `Rp150.000` dan `tabular-nums`, serta mendukung `isBalanceHidden` (`Rp ••••••`).
- **API Client (`web/src/lib/api.ts`):**
  - Default base URL: `import.meta.env.VITE_API_BASE_URL || 'https://kosflow-backend-iota.vercel.app/api/v1'`.
  - Timeout request `15_000 ms` dengan retry otomatis pada request `GET` untuk menangani cold start Neon PostgreSQL.
  - Menyisipkan `Authorization: Bearer <token>` secara otomatis, dan menangani refresh/pembersihan sesi saat `401`.
- **CORS Backend (`backend/src/index.ts`):**
  - Middleware `cors()` dari `hono/cors` aktif pada `/api/*` dan `/health`.
  - Mengizinkan origin lokal (`http://localhost:5173`, `http://localhost:4173`, `http://localhost:3000`), daftar origin di environment variable `CORS_ORIGINS`, serta fallback `https://*.vercel.app` bila `CORS_ORIGINS` belum diset.
  - Header yang diizinkan: `Content-Type`, `Authorization`, `Idempotency-Key`.

## 5. Fitur Keamanan Lokal & Kesiapan iOS Safari PWA

- **PIN 6-Digit Opsional (`web/src/lib/pinLock.ts`):**
  - PIN di-hash di sisi perangkat menggunakan Web Crypto API (`SHA-256` dengan 16-byte random salt) sebelum disimpan ke `localStorage`; PIN tidak pernah disimpan dalam teks polos maupun dikirim ke server.
  - Aplikasi otomatis mengunci ulang saat dibuka kembali atau setelah kembali dari background lebih dari 30 detik (`visibilitychange`).
  - `PinLockOverlay` dirender melalui portal `z-[100]` tanpa membongkar state form atau `BottomSheet` yang sedang terbuka.
- **Anti-Zoom & Safe Area iOS Safari:**
  - Seluruh kolom input, select, dan textarea memakai ukuran minimal `16px` pada layar mobile agar Safari iOS tidak melakukan zoom otomatis saat fokus.
  - Kontainer memakai `min-h-dvh` serta padding `env(safe-area-inset-top/bottom)` sehingga konten aman dari notch, Dynamic Island, dan `FloatingPillTabBar`.

## 6. Deployment di Vercel & Safari Add to Home Screen

1. Buat project Vercel baru dengan **Root Directory** = `web`.
2. **Framework Preset:** Vite (`npm run build`, output directory `dist`).
3. **Environment Variable (`web/.env.example`):**
   - `VITE_API_BASE_URL=https://kosflow-backend-iota.vercel.app/api/v1`
   - Pastikan juga `CORS_ORIGINS` (atau fallback `*.vercel.app`) di backend produksi mencakup domain preview/produksi Vercel web.
   - Pastikan `GEMINI_API_KEY` terisi pada environment backend Vercel agar endpoint `POST /api/v1/ocr/parse-receipt` berfungsi.
4. `web/vercel.json` menyediakan SPA rewrite:
   ```json
   {
     "rewrites": [{ "source": "/(.*)", "destination": "/index.html" }]
   }
   ```
   sehingga deep link undangan grup seperti `/join?code=DVDTZ2` langsung dimuat oleh router React tanpa 404.
5. **Instalasi di iPhone (Safari Add to Home Screen):**
   - Buka URL produksi KosFlow di **Safari** iPhone -> ketuk tombol **Share** -> pilih **Add to Home Screen** -> buka aplikasi dari ikon Layar Utama untuk pengalaman layar penuh (`display: standalone`).
