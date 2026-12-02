-- 002_payment_security_hardening.sql
-- SECURITY HARDENING for dues payments (per specialist review):
--  1. Private storage bucket + RLS read policies on `rt-attachments`
--     (proof of transfer is sensitive PII: bank account, name, ID card).
--  2. `dues_payments` BEFORE INSERT trigger forces server-authoritative
--     amount / household / rt_id from `dues_bills` — client cannot underpay
--     or pay for another household.
--  3. Idempotent + atomic `verify_dues_payment` RPC — replaces multi-step
--     client writes to prevent duplicate cash_ledger rows on double-tap/retry,
--     and re-reads the amount from `dues_bills` so cash_ledger cannot be
--     inflated/deflated by a tampered `dues_payments.amount`.

-- ============================================================================
-- 1. STORAGE: private bucket + per-RT RLS isolation
-- ============================================================================
UPDATE storage.buckets
SET public = false
WHERE id = 'rt-attachments';

DROP POLICY IF EXISTS rt_attachments_rt_read ON storage.objects;
CREATE POLICY rt_attachments_rt_read ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'rt-attachments'
    AND (storage.foldername(name))[1] IN (
      SELECT rt_id::text FROM profiles WHERE id = auth.uid()
    )
  );

DROP POLICY IF EXISTS rt_attachments_rt_write ON storage.objects;
CREATE POLICY rt_attachments_rt_write ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'rt-attachments'
    AND (storage.foldername(name))[1] IN (
      SELECT rt_id::text FROM profiles WHERE id = auth.uid()
    )
  );

-- ============================================================================
-- 2. dues_payments BEFORE INSERT validation
-- ============================================================================
CREATE OR REPLACE FUNCTION validate_dues_payment_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_bill_amount bigint;
  v_bill_household uuid;
  v_bill_rt uuid;
  v_user_rt uuid;
  v_user_household uuid;
  v_user_role text;
BEGIN
  IF NEW.bill_id IS NULL THEN
    RAISE EXCEPTION 'bill_id is required';
  END IF;

  SELECT amount, household_id, rt_id
    INTO v_bill_amount, v_bill_household, v_bill_rt
  FROM dues_bills
  WHERE id = NEW.bill_id;

  IF v_bill_amount IS NULL THEN
    RAISE EXCEPTION 'Invalid bill_id';
  END IF;

  SELECT rt_id, household_id, role
    INTO v_user_rt, v_user_household, v_user_role
  FROM profiles
  WHERE id = auth.uid();

  IF v_user_rt IS NULL THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;

  IF v_user_rt <> v_bill_rt THEN
    RAISE EXCEPTION 'Cannot pay bill from a different RT';
  END IF;

  -- Server-authoritative values (client-supplied values overwritten).
  NEW.amount := v_bill_amount;
  NEW.household_id := v_bill_household;
  NEW.rt_id := v_bill_rt;
  NEW.status := 'pending';

  -- Warga may only pay the bill for their own household.
  IF v_user_role = 'warga' THEN
    IF v_user_household IS NULL OR v_user_household <> v_bill_household THEN
      RAISE EXCEPTION 'Cannot pay for another household';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS dues_payments_validate_insert ON dues_payments;
CREATE TRIGGER dues_payments_validate_insert
  BEFORE INSERT ON dues_payments
  FOR EACH ROW EXECUTE FUNCTION validate_dues_payment_insert();

-- ============================================================================
-- 3. Atomic verification RPC
-- ============================================================================
CREATE OR REPLACE FUNCTION verify_dues_payment(
  p_payment_id uuid,
  p_approve boolean,
  p_notes text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_payment dues_payments%ROWTYPE;
  v_bill_amount bigint;
  v_uid uuid := auth.uid();
  v_role text;
  v_rt uuid;
  v_now timestamptz := now();
  v_new_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  SELECT role, rt_id INTO v_role, v_rt FROM profiles WHERE id = v_uid;
  IF v_role IS NULL THEN
    RAISE EXCEPTION 'Profile not found';
  END IF;
  IF v_role NOT IN ('bendahara', 'ketua_rt', 'super_admin') THEN
    RAISE EXCEPTION 'Forbidden: insufficient role';
  END IF;

  -- Row-lock makes the check+write atomic and idempotent.
  SELECT * INTO v_payment FROM dues_payments WHERE id = p_payment_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment not found';
  END IF;

  IF v_payment.rt_id <> v_rt AND v_role <> 'super_admin' THEN
    RAISE EXCEPTION 'Forbidden: rt_id mismatch';
  END IF;

  IF v_payment.status <> 'pending' THEN
    RAISE EXCEPTION 'Payment already processed (status=%)', v_payment.status;
  END IF;

  v_new_status := CASE WHEN p_approve THEN 'verified' ELSE 'rejected' END;

  UPDATE dues_payments
  SET status = v_new_status,
      verified_by = v_uid,
      verified_at = v_now,
      notes = CASE
        WHEN NOT p_approve AND p_notes IS NOT NULL AND length(p_notes) > 0
          THEN p_notes
        ELSE notes
      END
  WHERE id = p_payment_id;

  -- Re-read amount from server-authoritative source (dues_bills).
  IF v_payment.bill_id IS NOT NULL THEN
    SELECT amount INTO v_bill_amount FROM dues_bills WHERE id = v_payment.bill_id;

    UPDATE dues_bills
    SET status = CASE WHEN p_approve THEN 'paid' ELSE 'unpaid' END
    WHERE id = v_payment.bill_id;
  END IF;

  IF p_approve AND v_bill_amount IS NOT NULL THEN
    INSERT INTO cash_ledger (
      rt_id, type, category, description, amount,
      transaction_date, attachment_url, created_by
    ) VALUES (
      v_payment.rt_id, 'income', 'Iuran Warga',
      'Pembayaran iuran KK ' || COALESCE(v_payment.household_id::text, '-'),
      v_bill_amount,
      v_now, v_payment.proof_url, v_uid
    );
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'payment_id', p_payment_id,
    'status', v_new_status
  );
END;
$$;

GRANT EXECUTE ON FUNCTION verify_dues_payment(uuid, boolean, text) TO authenticated;