# SMART RT — Serverless Rp 0 Edition (Auto-Sync & Auto-Update)

Platform manajemen RT/RW modern yang dirancang agar **100% gratis operasional (Rp 0/bulan)**, langsung bisa diakses seluruh warga (Android, iPhone, Laptop), serta **auto-synchronize secara real-time** setiap kali pengurus atau warga memperbarui data.

## Arsitektur Rp 0 (Zero-Cost Production Stack)
- **Aplikasi Warga & Dashboard Pengurus:** 1 codebase **Flutter** (`apps/mobile`) → dikompilasi menjadi:
  - **PWA Web App** (`flutter build web --release`) → di-hosting gratis di **Cloudflare Pages** (bandwidth unlimited, SSL otomatis, **auto-update instan** untuk Android, iPhone, & Laptop).
  - **Android APK Native** (`flutter build apk --release`) → didistribusikan gratis via **GitHub Releases** dengan pengecekan versi otomatis (`app_config`).
- **Database, Auth, RBAC, Storage, & Real-Time Auto-Sync:** **Supabase Free Tier** (PostgreSQL + Row Level Security + Supabase Realtime + Storage + Edge Functions).
- **Push Notification (saat aplikasi tertutup):** **Firebase Cloud Messaging (FCM)** (Gratis).
- **Anti Auto-Pause & Auto-Deploy:** **GitHub Actions** (`.github/workflows/keep-supabase-alive.yml` setiap 3 hari + `.github/workflows/deploy-pwa-cloudflare.yml` otomatis setiap push ke `main`).

## Struktur Repositori
```text
SMART_RT_Serverless_Rp0/
├── docs/
│   └── BLUEPRINT_SMART_RT_SERVERLESS_RP0.md   # Blueprint teknis final, RBAC, sync & roadmap MVP
├── supabase/
│   ├── migrations/
│   │   └── 001_core_schema_rls_realtime.sql   # Skema inti + RLS RBAC + Optimistic Locking + Delta Sync + Realtime
│   └── functions/
│       └── notify-rt-update/index.ts          # Edge Function pemicu FCM Push Notification
├── apps/
│   └── mobile/                                # Flutter (Android APK + Web PWA)
│       ├── pubspec.yaml
│       ├── web/manifest.json                  # Manifest PWA (Add to Home Screen Android & iOS)
│       └── lib/
│           ├── main.dart
│           ├── core/
│           │   ├── env.dart                   # Konfigurasi --dart-define (zero hardcoded secrets)
│           │   ├── sync_engine.dart           # Realtime WebSocket + lifecycle pause/resume + Delta Sync RPC
│           │   ├── app_version_checker.dart   # Cek update versi APK/PWA otomatis
│           │   └── image_compressor.dart      # Kompresi foto <=150KB sebelum upload (hemat Storage 1 GB)
│           └── features/
│               └── dashboard/home_screen.dart # Layar MVP auto-sync pengumuman, iuran, kas, surat, laporan
└── .github/
    └── workflows/
        ├── keep-supabase-alive.yml            # Cron 3 hari sekali (cegah auto-pause 7 hari Supabase Free)
        └── deploy-pwa-cloudflare.yml          # Auto-build & deploy PWA ke Cloudflare Pages
```

## Langkah Setup Cepat (30 Menit)
1. **Buat Proyek Supabase Gratis** di `supabase.com`:
   - Buka **SQL Editor** → jalankan seluruh isi `supabase/migrations/001_core_schema_rls_realtime.sql`.
   - Buat bucket Storage bernama `rt-attachments` (Private, RLS aktif).
   - Catat `Project URL` dan `Anon Public Key`.
2. **Aktifkan Keep-Alive & Auto-Deploy GitHub Actions:**
   - Push folder ini ke GitHub repo Anda.
   - Di **GitHub → Settings → Secrets and variables → Actions**, tambahkan:
     - `SUPABASE_URL`, `SUPABASE_ANON_KEY`
     - `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `CF_PAGES_PROJECT_NAME`
3. **Jalankan & Build di Lokal / Antigravity:**
   ```bash
   cd apps/mobile
   flutter pub get
   # Jalankan lokal (Web / Chrome)
   flutter run -d chrome --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
   # Build APK Android untuk dibagikan di GitHub Releases
   flutter build apk --release --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
   # Build Web PWA untuk Cloudflare Pages
   flutter build web --release --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=xxx
   ```
