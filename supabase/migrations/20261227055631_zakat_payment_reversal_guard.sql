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
     AND NEW.cancellation_journal_entry_id IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=NEW.cancellation_journal_entry_id
         AND je.company_id=NEW.company_id
         AND je.is_posted=true
         AND NOT coalesce(je.is_deleted,false)
     ) THEN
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
     AND NOT private.has_company_permission(p_company_id,'zakat','manage')
     AND NOT private.has_company_permission(p_company_id,'zakat','review')
     AND NOT private.has_company_permission(p_company_id,'zakat','approve') THEN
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