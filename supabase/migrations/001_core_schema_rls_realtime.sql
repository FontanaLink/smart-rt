-- =============================================================================
-- SMART RT (Serverless Rp 0 Edition) — Core Schema, RLS RBAC, Realtime & Delta Sync
-- Compatible with Supabase PostgreSQL 15+
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. ENUM ROLES & STATUSES
DO $$ BEGIN
  CREATE TYPE rt_role AS ENUM ('warga', 'sekretaris', 'bendahara', 'ketua_rt', 'super_admin');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- 2. MULTI-TENANT RT UNITS
CREATE TABLE IF NOT EXISTS public.rt_units (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,               -- e.g. 'RT05-RW02-CURUG'
  name text NOT NULL,                      -- e.g. 'RT 05 / RW 02'
  kelurahan text DEFAULT '',
  kecamatan text DEFAULT '',
  kota text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 3. PROFILES (Linked to auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  household_id uuid NULL,
  full_name text NOT NULL,
  phone text DEFAULT '',
  role rt_role NOT NULL DEFAULT 'warga',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 4. HOUSEHOLDS (Kartu Keluarga / Rumah)
CREATE TABLE IF NOT EXISTS public.households (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  house_number text NOT NULL,              -- e.g. 'Blok B2 No. 14'
  head_of_family text NOT NULL,
  phone text DEFAULT '',
  occupancy_status text NOT NULL DEFAULT 'TETAP', -- TETAP | KONTRAK | KOSONG
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS fk_profiles_household,
  ADD CONSTRAINT fk_profiles_household FOREIGN KEY (household_id) REFERENCES public.households(id) ON DELETE SET NULL;

-- 5. RESIDENTS (Data Warga)
CREATE TABLE IF NOT EXISTS public.residents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  full_name text NOT NULL,
  relation_to_head text NOT NULL DEFAULT 'ANGGOTA',
  phone text DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 6. ANNOUNCEMENTS (Pengumuman Real-Time)
CREATE TABLE IF NOT EXISTS public.announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  author_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  title text NOT NULL,
  body text NOT NULL,
  category text NOT NULL DEFAULT 'UMUM',   -- UMUM | KEAMANAN | KERJA_BAKTI | KEUANGAN | DARURAT
  is_pinned boolean NOT NULL DEFAULT false,
  attachment_path text NULL,
  published_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 7. DUES BILLS & PAYMENTS (Iuran Warga)
CREATE TABLE IF NOT EXISTS public.dues_bills (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  period_ym text NOT NULL,                 -- e.g. '2026-12'
  title text NOT NULL DEFAULT 'Iuran Bulanan RT',
  amount bigint NOT NULL CHECK (amount >= 0),
  status text NOT NULL DEFAULT 'UNPAID',   -- UNPAID | PENDING_VERIFY | PAID
  due_date date NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1,
  UNIQUE (rt_id, household_id, period_ym, title)
);

CREATE TABLE IF NOT EXISTS public.dues_payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  bill_id uuid NOT NULL REFERENCES public.dues_bills(id) ON DELETE CASCADE,
  household_id uuid NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
  amount_paid bigint NOT NULL CHECK (amount_paid > 0),
  payment_method text NOT NULL DEFAULT 'TRANSFER', -- TRANSFER | QRIS | TUNAI
  proof_image_path text NULL,
  submitted_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  verified_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  verified_at timestamptz NULL,
  status text NOT NULL DEFAULT 'PENDING',  -- PENDING | VERIFIED | REJECTED
  notes text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 8. CASH LEDGER (Kas RT Transparan)
CREATE TABLE IF NOT EXISTS public.cash_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  entry_type text NOT NULL CHECK (entry_type IN ('IN', 'OUT')),
  category text NOT NULL,                  -- IURAN | DONASI | KEBERSIHAN | KEAMANAN | ACARA | LAINNYA
  description text NOT NULL,
  amount bigint NOT NULL CHECK (amount > 0),
  entry_date date NOT NULL DEFAULT CURRENT_DATE,
  proof_image_path text NULL,
  recorded_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 9. LETTER REQUESTS (Surat Pengantar RT)
CREATE TABLE IF NOT EXISTS public.letter_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  requester_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  household_id uuid REFERENCES public.households(id) ON DELETE SET NULL,
  letter_type text NOT NULL,               -- DOMISILI | KTP_KK | USAHA | SKTM | LAINNYA
  purpose text NOT NULL,
  letter_number text NULL,
  status text NOT NULL DEFAULT 'SUBMITTED', -- SUBMITTED | IN_REVIEW | APPROVED | REJECTED
  admin_notes text DEFAULT '',
  processed_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 10. CITIZEN REPORTS (Laporan / Aduan Warga)
CREATE TABLE IF NOT EXISTS public.citizen_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE RESTRICT,
  reporter_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text NOT NULL,
  category text NOT NULL DEFAULT 'FASILITAS', -- FASILITAS | KEAMANAN | KEBERSIHAN | LAINNYA
  photo_path text NULL,
  status text NOT NULL DEFAULT 'OPEN',        -- OPEN | IN_PROGRESS | RESOLVED
  resolution_note text DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  version integer NOT NULL DEFAULT 1
);

-- 11. FCM DEVICE TOKENS & APP VERSION CONFIG (Auto-Update)
CREATE TABLE IF NOT EXISTS public.device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE CASCADE,
  fcm_token text NOT NULL UNIQUE,
  platform text NOT NULL DEFAULT 'android',   -- android | web | ios
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.app_config (
  id text PRIMARY KEY DEFAULT 'default',
  latest_version text NOT NULL DEFAULT '1.0.0',
  min_supported_version text NOT NULL DEFAULT '1.0.0',
  force_update boolean NOT NULL DEFAULT false,
  apk_download_url text NOT NULL DEFAULT '',
  release_notes text NOT NULL DEFAULT 'Rilis perdana SMART RT',
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO public.app_config (id, latest_version, min_supported_version, force_update, release_notes)
VALUES ('default', '1.0.0', '1.0.0', false, 'Rilis perdana SMART RT Serverless Rp 0')
ON CONFLICT (id) DO NOTHING;

-- 12. AUDIT LOGS
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rt_id uuid NOT NULL REFERENCES public.rt_units(id) ON DELETE CASCADE,
  actor_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  table_name text NOT NULL,
  record_id uuid NOT NULL,
  action text NOT NULL,
  diff jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- =============================================================================
-- AUTO-TIMESTAMP & OPTIMISTIC LOCKING VERSION TRIGGER
-- =============================================================================
CREATE OR REPLACE FUNCTION public.bump_updated_at_and_version()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  NEW.version := COALESCE(OLD.version, 0) + 1;
  RETURN NEW;
END;
$$;

DO $$
DECLARE tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'profiles','households','residents','announcements',
    'dues_bills','dues_payments','cash_ledger','letter_requests','citizen_reports'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_bump_%I ON public.%I;', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_bump_%I BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.bump_updated_at_and_version();',
      tbl, tbl
    );
  END LOOP;
END $$;

-- =============================================================================
-- INDEXES FOR FAST DELTA SYNC (updated_at per rt_id)
-- =============================================================================
CREATE INDEX IF NOT EXISTS idx_announcements_rt_upd ON public.announcements (rt_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_dues_bills_rt_upd ON public.dues_bills (rt_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_dues_payments_rt_upd ON public.dues_payments (rt_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_cash_ledger_rt_upd ON public.cash_ledger (rt_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_letter_requests_rt_upd ON public.letter_requests (rt_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_citizen_reports_rt_upd ON public.citizen_reports (rt_id, updated_at DESC);

-- =============================================================================
-- RBAC HELPER FUNCTIONS & ROW LEVEL SECURITY (RLS)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.current_user_rt_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT rt_id FROM public.profiles WHERE id = auth.uid() AND deleted_at IS NULL LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS rt_role LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT role FROM public.profiles WHERE id = auth.uid() AND deleted_at IS NULL LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_user_household_id()
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT household_id FROM public.profiles WHERE id = auth.uid() AND deleted_at IS NULL LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_rt_committee()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT public.current_user_role() IN ('sekretaris', 'bendahara', 'ketua_rt', 'super_admin');
$$;

-- Enable RLS on all operational tables
ALTER TABLE public.rt_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.residents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.announcements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dues_bills ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.dues_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cash_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.letter_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.citizen_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Policies: app_config (public read for auto-update version check; admin write)
DROP POLICY IF EXISTS "app_config_read_all" ON public.app_config;
CREATE POLICY "app_config_read_all" ON public.app_config FOR SELECT USING (true);

DROP POLICY IF EXISTS "app_config_admin_write" ON public.app_config;
CREATE POLICY "app_config_admin_write" ON public.app_config FOR ALL
  USING (public.current_user_role() IN ('ketua_rt', 'super_admin'));

-- Policies: profiles
DROP POLICY IF EXISTS "profiles_read_same_rt" ON public.profiles;
CREATE POLICY "profiles_read_same_rt" ON public.profiles FOR SELECT
  USING (id = auth.uid() OR (rt_id = public.current_user_rt_id() AND public.is_rt_committee()));

DROP POLICY IF EXISTS "profiles_update_self_or_admin" ON public.profiles;
CREATE POLICY "profiles_update_self_or_admin" ON public.profiles FOR UPDATE
  USING (id = auth.uid() OR (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('ketua_rt', 'super_admin')));

-- Policies: announcements (all warga in RT can read; committee manages)
DROP POLICY IF EXISTS "announcements_read_rt" ON public.announcements;
CREATE POLICY "announcements_read_rt" ON public.announcements FOR SELECT
  USING (rt_id = public.current_user_rt_id());

DROP POLICY IF EXISTS "announcements_write_committee" ON public.announcements;
CREATE POLICY "announcements_write_committee" ON public.announcements FOR ALL
  USING (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('sekretaris', 'ketua_rt', 'super_admin'));

-- Policies: cash_ledger (transparent read for RT; bendahara/ketua_rt write)
DROP POLICY IF EXISTS "cash_ledger_read_rt" ON public.cash_ledger;
CREATE POLICY "cash_ledger_read_rt" ON public.cash_ledger FOR SELECT
  USING (rt_id = public.current_user_rt_id());

DROP POLICY IF EXISTS "cash_ledger_write_finance" ON public.cash_ledger;
CREATE POLICY "cash_ledger_write_finance" ON public.cash_ledger FOR ALL
  USING (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('bendahara', 'ketua_rt', 'super_admin'));

-- Policies: dues_bills & dues_payments
DROP POLICY IF EXISTS "dues_bills_read" ON public.dues_bills;
CREATE POLICY "dues_bills_read" ON public.dues_bills FOR SELECT
  USING (rt_id = public.current_user_rt_id() AND (household_id = public.current_user_household_id() OR public.is_rt_committee()));

DROP POLICY IF EXISTS "dues_bills_write_finance" ON public.dues_bills;
CREATE POLICY "dues_bills_write_finance" ON public.dues_bills FOR ALL
  USING (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('bendahara', 'ketua_rt', 'super_admin'));

DROP POLICY IF EXISTS "dues_payments_read" ON public.dues_payments;
CREATE POLICY "dues_payments_read" ON public.dues_payments FOR SELECT
  USING (rt_id = public.current_user_rt_id() AND (household_id = public.current_user_household_id() OR public.is_rt_committee()));

DROP POLICY IF EXISTS "dues_payments_insert_warga" ON public.dues_payments;
CREATE POLICY "dues_payments_insert_warga" ON public.dues_payments FOR INSERT
  WITH CHECK (rt_id = public.current_user_rt_id() AND (household_id = public.current_user_household_id() OR public.current_user_role() IN ('bendahara', 'ketua_rt', 'super_admin')));

DROP POLICY IF EXISTS "dues_payments_verify_finance" ON public.dues_payments;
CREATE POLICY "dues_payments_verify_finance" ON public.dues_payments FOR UPDATE
  USING (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('bendahara', 'ketua_rt', 'super_admin'));

-- Policies: letter_requests
DROP POLICY IF EXISTS "letters_read" ON public.letter_requests;
CREATE POLICY "letters_read" ON public.letter_requests FOR SELECT
  USING (rt_id = public.current_user_rt_id() AND (requester_id = auth.uid() OR public.is_rt_committee()));

DROP POLICY IF EXISTS "letters_insert_warga" ON public.letter_requests;
CREATE POLICY "letters_insert_warga" ON public.letter_requests FOR INSERT
  WITH CHECK (rt_id = public.current_user_rt_id() AND requester_id = auth.uid());

DROP POLICY IF EXISTS "letters_update_committee" ON public.letter_requests;
CREATE POLICY "letters_update_committee" ON public.letter_requests FOR UPDATE
  USING (rt_id = public.current_user_rt_id() AND public.current_user_role() IN ('sekretaris', 'ketua_rt', 'super_admin'));

-- Policies: citizen_reports
DROP POLICY IF EXISTS "reports_read_rt" ON public.citizen_reports;
CREATE POLICY "reports_read_rt" ON public.citizen_reports FOR SELECT
  USING (rt_id = public.current_user_rt_id());

DROP POLICY IF EXISTS "reports_insert_warga" ON public.citizen_reports;
CREATE POLICY "reports_insert_warga" ON public.citizen_reports FOR INSERT
  WITH CHECK (rt_id = public.current_user_rt_id() AND reporter_id = auth.uid());

DROP POLICY IF EXISTS "reports_update_committee" ON public.citizen_reports;
CREATE POLICY "reports_update_committee" ON public.citizen_reports FOR UPDATE
  USING (rt_id = public.current_user_rt_id() AND (reporter_id = auth.uid() OR public.is_rt_committee()));

-- Policies: device_tokens (own user only)
DROP POLICY IF EXISTS "device_tokens_self" ON public.device_tokens;
CREATE POLICY "device_tokens_self" ON public.device_tokens FOR ALL
  USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

-- =============================================================================
-- DELTA SYNC RPC (Downloads ONLY records updated after p_since)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.get_rt_delta_sync(p_since timestamptz DEFAULT '1970-01-01T00:00:00Z')
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER AS $$
DECLARE
  v_rt_id uuid := public.current_user_rt_id();
BEGIN
  IF v_rt_id IS NULL THEN
    RETURN jsonb_build_object('error', 'PROFILE_NOT_FOUND');
  END IF;

  RETURN jsonb_build_object(
    'server_time', now(),
    'rt_id', v_rt_id,
    'announcements', COALESCE((SELECT jsonb_agg(t) FROM (SELECT * FROM public.announcements WHERE rt_id = v_rt_id AND updated_at > p_since ORDER BY updated_at DESC LIMIT 100) t), '[]'::jsonb),
    'dues_bills', COALESCE((SELECT jsonb_agg(t) FROM (SELECT * FROM public.dues_bills WHERE rt_id = v_rt_id AND updated_at > p_since ORDER BY updated_at DESC LIMIT 200) t), '[]'::jsonb),
    'cash_ledger', COALESCE((SELECT jsonb_agg(t) FROM (SELECT * FROM public.cash_ledger WHERE rt_id = v_rt_id AND updated_at > p_since ORDER BY entry_date DESC LIMIT 200) t), '[]'::jsonb),
    'letter_requests', COALESCE((SELECT jsonb_agg(t) FROM (SELECT * FROM public.letter_requests WHERE rt_id = v_rt_id AND updated_at > p_since ORDER BY updated_at DESC LIMIT 100) t), '[]'::jsonb),
    'citizen_reports', COALESCE((SELECT jsonb_agg(t) FROM (SELECT * FROM public.citizen_reports WHERE rt_id = v_rt_id AND updated_at > p_since ORDER BY updated_at DESC LIMIT 100) t), '[]'::jsonb)
  );
END;
$$;

-- =============================================================================
-- ENABLE SUPABASE REALTIME AUTO-SYNCHRONIZE PUBLICATION
-- =============================================================================
DO $$
DECLARE tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'announcements','dues_bills','dues_payments','cash_ledger','letter_requests','citizen_reports','app_config'
  ] LOOP
    BEGIN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I;', tbl);
    EXCEPTION WHEN duplicate_object THEN
      NULL;
    END;
  END LOOP;
END $$;
