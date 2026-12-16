# 04 — KosFlow Web PWA (`web/`) & Deployment Vercel

Dokumen ini mendokumentasikan arsitektur, struktur modul, konfigurasi Progressive Web App (PWA), dan panduan deployment untuk klien web mobile-first **KosFlow** (`web/`).

## 1. Tujuan & Posisi dalam Monorepo

- `web/` adalah klien **Mobile-First Web PWA** (React + TypeScript strict + Vite + Tailwind CSS + `vite-plugin-pwa`) yang mengonsumsi langsung REST API produksi di `https://kosflow-backend-iota.vercel.app/api/v1`.
- Folder `ios/` tetap disimpan sebagai arsip tanpa perubahan, dan kontrak API (`docs/03-api-contract.md`) serta token desain (`DESIGN.md`) dipertahankan konsisten lintas platform.
- Tampilan penuh (*full-bleed*) pada perangkat mobile (termasuk iPhone *Add to Home Screen* dengan `env(safe-area-inset-*)`), serta terpusat rapi dalam bingkai `max-w-[430px]` pada layar desktop.

## 2. Struktur Folder `web/`

```text
web/
├── index.html                  # Meta PWA iOS/Android, viewport-fit=cover, dan title
├── package.json                # Vite, React 19, TypeScript, Tailwind CSS, vite-plugin-pwa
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
    ├── index.css               # Design tokens (Light/Dark) & utility safe-area
    ├── lib/
    │   ├── api.ts              # HTTP client (Bearer JWT, retry GET cold start, timeout 15s)
    │   ├── format.ts           # Formatter integer Rupiah & tanggal lokal Indonesia
    │   └── cache.ts            # Offline read cache berbasis localStorage
    ├── stores/
    │   ├── authStore.ts        # Sesi token, profil user (/auth/me), & pendingInviteCode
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
        └── tabs/               # MainLayout & placeholder fungsional 4 tab utama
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

## 5. Deployment di Vercel

1. Buat project Vercel baru dengan **Root Directory** = `web`.
2. **Framework Preset:** Vite (`npm run build`, output directory `dist`).
3. **Environment Variable (opsional):**
   - `VITE_API_BASE_URL=https://kosflow-backend-iota.vercel.app/api/v1`
4. `web/vercel.json` menyediakan SPA rewrite:
   ```json
   {
     "rewrites": [{ "source": "/(.*)", "destination": "/index.html" }]
   }
   ```
   sehingga deep link undangan grup seperti `/join?code=DVDTZ2` langsung dimuat oleh router React tanpa 404.
