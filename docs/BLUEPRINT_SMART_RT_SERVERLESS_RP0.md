# BLUEPRINT TEKNIS FINAL — SMART RT (SERVERLESS RP 0 EDITION)

- **Nama Proyek:** SMART RT (`smart_rt`)
- **Stack:** `monorepo` (Flutter Mobile + Flutter Web PWA + Supabase PostgreSQL/RLS/Realtime/Edge Functions + Cloudflare Pages + FCM)
- **Mode:** `MULTI_FILE`
- **Target Biaya Operasional:** **Rp 0 / bulan** (100% memanfaatkan Free Tier produksi)

---

## 1. Tujuan & Prinsip Arsitektur
1. **Satu Sumber Kebenaran (Single Source of Truth):** Seluruh data warga, KK, iuran, kas transparan, surat pengantar, pengumuman, dan aduan warga tersimpan terpusat di PostgreSQL Supabase dengan isolasi multi-RT (`rt_id`).
2. **Auto-Synchronize 3 Lapis:**
   - **Lapis 1 (Aplikasi Terbuka):** Supabase Realtime (`postgres_changes` di-filter `rt_id=eq.<id>`) mendorong perubahan langsung ke seluruh layar warga & pengurus dalam < 1 detik.
   - **Lapis 2 (Offline / Sinyal Putus):** Cache lokal + RPC Delta Sync (`get_rt_delta_sync(p_since)`) yang hanya mengunduh baris dengan `updated_at > last_sync_at` (termasuk `deleted_at` untuk *soft delete*).
   - **Lapis 3 (Aplikasi Tertutup):** Supabase Edge Function (`notify-rt-update`) mengirim push notification via **Firebase Cloud Messaging (FCM)** sehingga warga langsung menerima notifikasi pengumuman/tagihan/surat selesai.
3. **Publish & Auto-Update Tanpa Biaya Toko Aplikasi:**
   - **PWA di Cloudflare Pages:** Warga Android, iPhone, dan Laptop pengurus cukup membuka 1 link dan *Add to Home Screen*. Setiap *push* ke GitHub otomatis memperbarui aplikasi seluruh warga seketika.
   - **Direct APK via GitHub Releases (Opsional Android):** Aplikasi mengecek tabel `app_config` saat dibuka dan menampilkan banner update otomatis jika ada rilis APK baru.

---

## 2. Guardrail Free-Tier (Agar Tidak Pernah Mati / Mentok Kuota)

| Batasan Free Tier | Risiko | Mitigasi Terpasang di Repo Ini |
| :--- | :--- | :--- |
| Supabase pause setelah 7 hari idle | Database mati jika RT sepi 1 minggu | `.github/workflows/keep-supabase-alive.yml` ping ringan tiap 3 hari sekali |
| Supabase Storage 1 GB | Foto bukti transfer mentah (3-5 MB) cepat memenuhi kuota | `image_compressor.dart` mengompres foto di HP menjadi maks 1080px / ~150 KB (~6.500 foto per 1 GB) |
| Supabase Realtime 200 koneksi bersamaan | Koneksi nyangkut di background | `sync_engine.dart` melepas channel saat `AppLifecycleState.paused` dan *delta sync* ulang saat `resumed` |
| Konflik edit 2 pengurus bersamaan | Saldo kas / status iuran tertimpa | Optimistic Locking via kolom `version` + trigger auto-increment & `audit_logs` |

---

## 3. Matriks RBAC (Row Level Security PostgreSQL)

Keamanan **tidak** bergantung pada UI semata — seluruh hak akses dikunci langsung di PostgreSQL RLS (`001_core_schema_rls_realtime.sql`):

| Modul / Tabel | Warga (`warga`) | Sekretaris (`sekretaris`) | Bendahara (`bendahara`) | Ketua RT / Admin (`ketua_rt`, `super_admin`) |
| :--- | :--- | :--- | :--- | :--- |
| `announcements` | Read (RT sendiri) | Create / Update / Soft-Delete | Read | Full CRUD (RT sendiri) |
| `households` & `residents` | Read KK sendiri | Full CRUD (RT sendiri) | Read (RT sendiri) | Full CRUD (RT sendiri) |
| `dues_bills` & `dues_payments` | Read KK sendiri + Upload Bukti Bayar | Read | Full CRUD + Verifikasi Lunas | Full CRUD + Verifikasi |
| `cash_ledger` (Kas RT Transparan) | Read (RT sendiri, transparansi) | Read | Create / Update (tercatat di Audit Log) | Full CRUD + Audit |
| `letter_requests` (Surat Pengantar) | Create & Read milik sendiri | Proses / Terbitkan Nomor Surat | Read | Approve / Reject / Selesai |
| `citizen_reports` (Aduan Warga) | Create & Read (RT sendiri) | Update Status | Update Status | Full CRUD |
| `app_config` | Read | Read | Read | Update Versi Rilis |

---

## 4. Roadmap Implementasi Bertahap

### Phase 1 — MVP Siap Pakai Warga (Minggu 1–2)
1. Setup Supabase + jalankan `001_core_schema_rls_realtime.sql` + aktifkan Auth (Email/OTP/WhatsApp magic link).
2. Deploy Flutter Web PWA ke Cloudflare Pages via `.github/workflows/deploy-pwa-cloudflare.yml`.
3. Fitur aktif: Pengumuman Real-Time, Transparansi Saldo & Mutasi Kas RT, Status Iuran Bulanan + Upload Bukti Transfer terkompresi, dan Pengajuan Surat Pengantar.

### Phase 2 — Operasional Pengurus Lengkap & Notifikasi (Minggu 3–4)
1. Aktifkan Edge Function `notify-rt-update` + FCM untuk push notification saat aplikasi tertutup.
2. Tambah modul Aduan/Laporan Warga berfoto + tracking status (`BARU` → `DIPROSES` → `SELESAI`).
3. Ekspor laporan kas bulanan ke PDF/Excel langsung dari aplikasi untuk dibagikan ke grup WA RT.
4. Build APK perdana (`flutter build apk --release`) dan publikasikan ke GitHub Releases + isi `app_config`.

### Phase 3 — Ekspansi Multi-RT / RW & Analitik (Bulan 2+)
1. Onboarding RT lain dalam 1 RW (isolasi data otomatis lewat `rt_id` RLS).
2. Integrasi QRIS statis RT di layar pembayaran iuran + rekap tunggakan otomatis.
3. Opsional: custom domain (mis. `smartrt05.my.id`) dan publikasi Google Play Store jika kas RT sudah tersedia.
