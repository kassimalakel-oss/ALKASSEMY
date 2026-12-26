-- Resolve base_currency_id even for legacy company_settings rows that only
-- contain base_currency_code. Keep the same conversion direction as AccountingService.
CREATE OR REPLACE FUNCTION public.calculate_journal_detail_base_currency()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
  v_company_id uuid;
  v_base_currency_id uuid;
  v_base_currency_code varchar(10);
  v_transaction_currency_id uuid;
  v_rate numeric;
BEGIN
  SELECT company_id INTO v_company_id
  FROM public.journal_entries
  WHERE id = NEW.entry_id;

  SELECT
    COALESCE(
      cs.base_currency_id,
      base_cur.id,
      (SELECT c.id FROM public.currencies c WHERE c.code = cs.base_currency_code LIMIT 1)
    ),
    COALESCE(NULLIF(cs.base_currency_code, ''), base_cur.code, 'YER')
  INTO v_base_currency_id, v_base_currency_code
  FROM public.company_settings cs
  LEFT JOIN public.currencies base_cur ON base_cur.id = cs.base_currency_id
  WHERE cs.company_id = v_company_id
  LIMIT 1;

  v_base_currency_code := COALESCE(v_base_currency_code, 'YER');
  IF NEW.currency_code IS NULL THEN
    NEW.currency_code := v_base_currency_code;
  END IF;

  IF NEW.currency_code = v_base_currency_code THEN
    NEW.exchange_rate := 1;
    NEW.base_currency_debit := COALESCE(NEW.debit, 0);
    NEW.base_currency_credit := COALESCE(NEW.credit, 0);
    RETURN NEW;
  END IF;

  SELECT id INTO v_transaction_currency_id
  FROM public.currencies WHERE code = NEW.currency_code LIMIT 1;

  IF v_base_currency_id IS NULL OR v_transaction_currency_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'تعذر تحديد العملة الأساسية أو عملة سطر القيد';
  END IF;

  SELECT exchange_rate INTO v_rate
  FROM public.company_exchange_rates
  WHERE company_id = v_company_id
    AND from_currency_id = v_base_currency_id
    AND to_currency_id = v_transaction_currency_id
    AND rate_type = 'SPOT' AND is_current = true
  ORDER BY effective_from DESC LIMIT 1;

  IF v_rate IS NULL THEN
    SELECT exchange_rate INTO v_rate
    FROM public.company_exchange_rates
    WHERE company_id = v_company_id
      AND from_currency_id = v_transaction_currency_id
      AND to_currency_id = v_base_currency_id
      AND rate_type = 'SPOT' AND is_current = true
    ORDER BY effective_from DESC LIMIT 1;
    IF v_rate IS NOT NULL AND v_rate > 0 THEN
      v_rate := 1 / v_rate;
    END IF;
  END IF;

  IF v_rate IS NULL OR v_rate <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = format('لا يوجد سعر صرف حالي صالح من %s إلى %s', v_base_currency_code, NEW.currency_code);
  END IF;

  NEW.exchange_rate := v_rate;
  NEW.base_currency_debit := COALESCE(NEW.debit, 0) / v_rate;
  NEW.base_currency_credit := COALESCE(NEW.credit, 0) / v_rate;
  RETURN NEW;
END;
$function$;
