-- Voucher-backed Zakat payments with base-currency reconciliation and cancellation reversal.
CREATE UNIQUE INDEX IF NOT EXISTS ux_zakat_payments_voucher_id
  ON zakat_private.payments(voucher_id) WHERE voucher_id IS NOT NULL;

ALTER TABLE zakat_private.payments
  ADD CONSTRAINT payments_voucher_id_fkey
  FOREIGN KEY (voucher_id) REFERENCES public.payment_vouchers(id) ON DELETE RESTRICT;

ALTER TABLE zakat_private.payments
  ADD CONSTRAINT payments_journal_entry_id_fkey
  FOREIGN KEY (journal_entry_id) REFERENCES public.journal_entries(id) ON DELETE RESTRICT;

CREATE OR REPLACE FUNCTION public.get_company_zakat_available_payment_vouchers(p_company_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_base_currency text;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Authentication required';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_actor AND up.company_id=p_company_id AND coalesce(up.is_active,false)
  ) AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company access denied';
  END IF;
  IF NOT private.has_company_permission(p_company_id,'zakat','view')
     AND NOT private.has_company_permission(p_company_id,'zakat','manage') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Missing zakat.view permission';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code)
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  ORDER BY cs.updated_at DESC NULLS LAST
  LIMIT 1;
  IF v_base_currency IS NULL OR btrim(v_base_currency)='' THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Company base currency is not configured';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id',x.id,'voucher_number',x.voucher_number,'payment_date',x.payment_date,
    'amount',x.amount,'currency_code',x.currency_code,'exchange_rate',x.exchange_rate,
    'base_amount',x.base_amount,'payment_method',x.payment_method,
    'reference_number',x.reference_number,'journal_entry_id',x.journal_entry_id
  ) ORDER BY x.payment_date DESC,x.voucher_number),'[]'::jsonb)
  INTO v_result
  FROM (
    SELECT pv.id,pv.voucher_number,pv.date payment_date,pv.amount,
      upper(pv.currency) currency_code,pv.exchange_rate,
      COALESCE(pv.base_currency_amount,
        public.round_currency_amount(pv.amount/NULLIF(pv.exchange_rate,0),v_base_currency)) base_amount,
      pv.payment_method,pv.reference_number,pv.journal_entry_id
    FROM public.payment_vouchers pv
    JOIN public.journal_entries je ON je.id=pv.journal_entry_id
    WHERE pv.company_id=p_company_id
      AND pv.status='posted'
      AND pv.journal_entry_id IS NOT NULL
      AND je.company_id=p_company_id
      AND je.is_posted=true
      AND NOT coalesce(je.is_deleted,false)
      AND pv.cancellation_journal_entry_id IS NULL
      AND pv.cancelled_at IS NULL
      AND pv.exchange_rate>0
      AND pv.amount>0
      AND NOT EXISTS(
        SELECT 1 FROM zakat_private.payments zp
        WHERE zp.voucher_id=pv.id
      )
  ) x;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_company_zakat_payments(p_company_id uuid, p_calculation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_result jsonb;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Authentication required';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_actor AND up.company_id=p_company_id AND coalesce(up.is_active,false)
  ) AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company access denied';
  END IF;
  IF NOT private.has_company_permission(p_company_id,'zakat','view')
     AND NOT private.has_company_permission(p_company_id,'zakat','manage') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Missing zakat.view permission';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id',zp.id,'calculation_id',zp.calculation_id,'payment_date',zp.payment_date,
    'amount',zp.amount,'currency_code',zp.currency_code,'exchange_rate',zp.exchange_rate,
    'base_amount',zp.base_amount,'payment_method',zp.payment_method,
    'reference_number',zp.reference_number,'voucher_id',zp.voucher_id,
    'voucher_number',pv.voucher_number,'journal_entry_id',zp.journal_entry_id,
    'status',zp.status,'notes',zp.notes,'created_at',zp.created_at
  ) ORDER BY zp.payment_date,zp.created_at),'[]'::jsonb)
  INTO v_result
  FROM zakat_private.payments zp
  LEFT JOIN public.payment_vouchers pv ON pv.id=zp.voucher_id
  WHERE zp.company_id=p_company_id
    AND (p_calculation_id IS NULL OR zp.calculation_id=p_calculation_id);
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_company_zakat_payment(p_company_id uuid, p_calculation_id uuid, p_voucher_id uuid, p_notes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_calc zakat_private.calculations%ROWTYPE;
  v_voucher public.payment_vouchers%ROWTYPE;
  v_journal public.journal_entries%ROWTYPE;
  v_base_currency text;
  v_base_amount numeric;
  v_gl_debit numeric;
  v_gl_credit numeric;
  v_detail_count integer;
  v_missing_fx integer;
  v_paid_before numeric;
  v_payment_id uuid;
BEGIN
  IF v_actor IS NULL OR p_company_id IS NULL OR p_calculation_id IS NULL OR p_voucher_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Company, calculation and posted payment voucher are required';
  END IF;
  IF NOT EXISTS(
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_actor AND up.company_id=p_company_id AND coalesce(up.is_active,false)
  ) AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company access denied';
  END IF;
  IF NOT private.has_company_permission(p_company_id,'zakat','manage') THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Missing zakat.manage permission';
  END IF;
  IF length(btrim(coalesce(p_notes,'')))>1000 THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Payment notes must not exceed 1000 characters';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('zakat-payment:'||p_voucher_id::text,0));
  SELECT * INTO v_calc
  FROM zakat_private.calculations
  WHERE id=p_calculation_id AND company_id=p_company_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Zakat calculation not found for this company';
  END IF;
  IF v_calc.status NOT IN ('approved','partially_paid') THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Only an approved Zakat calculation can receive payments';
  END IF;
  IF coalesce(v_calc.amount_due,0)<=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='There is no positive Zakat amount due';
  END IF;

  SELECT * INTO v_voucher
  FROM public.payment_vouchers
  WHERE id=p_voucher_id AND company_id=p_company_id
  FOR UPDATE;
  IF NOT FOUND OR v_voucher.status IS DISTINCT FROM 'posted'
     OR v_voucher.journal_entry_id IS NULL
     OR v_voucher.cancellation_journal_entry_id IS NOT NULL
     OR v_voucher.cancelled_at IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='A posted, uncancelled payment voucher is required';
  END IF;
  IF v_voucher.amount<=0 OR v_voucher.exchange_rate<=0
     OR nullif(btrim(v_voucher.currency),'') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Payment voucher amount, currency or exchange rate is invalid';
  END IF;
  IF v_voucher.base_currency_code IS NOT NULL
     AND upper(v_voucher.base_currency_code)<>upper(v_calc.currency_code) THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Voucher base currency does not match the approved Zakat calculation';
  END IF;

  SELECT * INTO v_journal
  FROM public.journal_entries
  WHERE id=v_voucher.journal_entry_id
  FOR UPDATE;
  IF NOT FOUND OR v_journal.company_id IS DISTINCT FROM p_company_id
     OR v_journal.is_posted IS DISTINCT FROM true
     OR coalesce(v_journal.is_deleted,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Voucher journal entry is not a valid posted entry for this company';
  END IF;

  SELECT count(*),
    coalesce(sum(CASE
      WHEN jd.base_currency_debit IS NOT NULL THEN jd.base_currency_debit
      WHEN coalesce(jd.debit,0)=0 THEN 0
      WHEN upper(coalesce(jd.currency_code,v_journal.currency_code,v_journal.currency,v_calc.currency_code))=upper(v_calc.currency_code) THEN jd.debit
      ELSE NULL END),0),
    coalesce(sum(CASE
      WHEN jd.base_currency_credit IS NOT NULL THEN jd.base_currency_credit
      WHEN coalesce(jd.credit,0)=0 THEN 0
      WHEN upper(coalesce(jd.currency_code,v_journal.currency_code,v_journal.currency,v_calc.currency_code))=upper(v_calc.currency_code) THEN jd.credit
      ELSE NULL END),0),
    count(*) FILTER(WHERE
      upper(coalesce(jd.currency_code,v_journal.currency_code,v_journal.currency,v_calc.currency_code))<>upper(v_calc.currency_code)
      AND ((jd.base_currency_debit IS NULL AND coalesce(jd.debit,0)<>0)
        OR (jd.base_currency_credit IS NULL AND coalesce(jd.credit,0)<>0)))
  INTO v_detail_count,v_gl_debit,v_gl_credit,v_missing_fx
  FROM public.journal_details jd
  WHERE jd.entry_id=v_journal.id;
  IF v_detail_count=0 OR v_missing_fx>0 OR abs(v_gl_debit-v_gl_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Voucher journal is empty, unbalanced, or missing base-currency amounts';
  END IF;

  v_base_amount:=COALESCE(
    v_voucher.base_currency_amount,
    public.round_currency_amount(v_voucher.amount/v_voucher.exchange_rate,v_calc.currency_code)
  );
  IF v_base_amount<=0 OR abs(v_gl_debit-v_base_amount)>0.01 OR abs(v_gl_credit-v_base_amount)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Voucher amount does not reconcile to its posted journal entry in base currency';
  END IF;

  IF EXISTS(SELECT 1 FROM zakat_private.payments WHERE voucher_id=p_voucher_id) THEN
    RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='This payment voucher is already linked to a Zakat payment';
  END IF;
  SELECT coalesce(sum(base_amount),0) INTO v_paid_before
  FROM zakat_private.payments
  WHERE calculation_id=p_calculation_id AND status='recorded';
  IF v_paid_before+v_base_amount>v_calc.amount_due+0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='This payment would exceed the approved Zakat amount due';
  END IF;

  INSERT INTO zakat_private.payments(
    company_id,calculation_id,payment_date,amount,currency_code,exchange_rate,
    base_amount,payment_method,reference_number,voucher_id,journal_entry_id,
    status,notes,created_by
  ) VALUES (
    p_company_id,p_calculation_id,v_voucher.date,v_voucher.amount,
    upper(v_voucher.currency),v_voucher.exchange_rate,v_base_amount,
    v_voucher.payment_method,coalesce(v_voucher.reference_number,v_voucher.voucher_number),
    v_voucher.id,v_voucher.journal_entry_id,'recorded',nullif(btrim(p_notes),''),v_actor
  ) RETURNING id INTO v_payment_id;

  UPDATE zakat_private.calculations
  SET status=CASE WHEN v_paid_before+v_base_amount>=amount_due-0.01
    THEN 'paid' ELSE 'partially_paid' END,
    updated_at=now()
  WHERE id=p_calculation_id AND company_id=p_company_id;
  RETURN v_payment_id;
END;
$function$;

CREATE OR REPLACE FUNCTION zakat_private.sync_zakat_payment_voucher_cancellation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'zakat_private', 'pg_temp'
AS $function$
DECLARE
  v_calculation_id uuid;
  v_company_id uuid;
  v_due numeric;
  v_paid numeric;
BEGIN
  IF NEW.status='cancelled'
     AND OLD.status IS DISTINCT FROM 'cancelled'
     AND NEW.cancellation_journal_entry_id IS NOT NULL THEN
    UPDATE zakat_private.payments
    SET status='reversed'
    WHERE voucher_id=NEW.id AND status='recorded'
    RETURNING calculation_id,company_id INTO v_calculation_id,v_company_id;
    IF v_calculation_id IS NOT NULL THEN
      SELECT amount_due INTO v_due
      FROM zakat_private.calculations
      WHERE id=v_calculation_id AND company_id=v_company_id
      FOR UPDATE;
      SELECT coalesce(sum(base_amount),0) INTO v_paid
      FROM zakat_private.payments
      WHERE calculation_id=v_calculation_id AND status='recorded';
      UPDATE zakat_private.calculations
      SET status=CASE
        WHEN v_paid>=coalesce(v_due,0)-0.01 THEN 'paid'
        WHEN v_paid>0 THEN 'partially_paid'
        ELSE 'approved'
      END,
      updated_at=now()
      WHERE id=v_calculation_id AND company_id=v_company_id
        AND status IN ('paid','partially_paid','approved');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_sync_zakat_payment_voucher_cancellation ON public.payment_vouchers;
CREATE TRIGGER trg_sync_zakat_payment_voucher_cancellation
AFTER UPDATE OF status,cancellation_journal_entry_id ON public.payment_vouchers
FOR EACH ROW EXECUTE FUNCTION zakat_private.sync_zakat_payment_voucher_cancellation();

REVOKE ALL ON FUNCTION zakat_private.sync_zakat_payment_voucher_cancellation() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.get_company_zakat_available_payment_vouchers(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_company_zakat_payments(uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_company_zakat_payment(uuid,uuid,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_company_zakat_available_payment_vouchers(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_company_zakat_payments(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_company_zakat_payment(uuid,uuid,uuid,text) TO authenticated;
