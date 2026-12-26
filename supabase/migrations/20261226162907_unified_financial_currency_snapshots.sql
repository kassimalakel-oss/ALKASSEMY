-- Company-scoped FX resolver and canonical financial currency snapshots.
ALTER TABLE public.payments ADD COLUMN IF NOT EXISTS original_exchange_rate numeric;
ALTER TABLE public.payment_vouchers
  ADD COLUMN IF NOT EXISTS base_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_amount numeric,
  ADD COLUMN IF NOT EXISTS base_currency_amount numeric;
ALTER TABLE public.receipt_vouchers ADD COLUMN IF NOT EXISTS base_currency_code varchar(3);

CREATE OR REPLACE FUNCTION private.resolve_company_exchange_rate(p_company_id uuid, p_from_currency_code text, p_to_currency_code text, p_effective_at timestamp with time zone DEFAULT now(), p_rate_type text DEFAULT 'SPOT'::text)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_from_id uuid;
  v_to_id uuid;
  v_rate numeric;
  v_at timestamptz := COALESCE(p_effective_at, now());
BEGIN
  IF upper(p_from_currency_code) = upper(p_to_currency_code) THEN RETURN 1; END IF;
  SELECT id INTO v_from_id FROM public.currencies WHERE upper(code) = upper(p_from_currency_code) AND is_active = true;
  SELECT id INTO v_to_id FROM public.currencies WHERE upper(code) = upper(p_to_currency_code) AND is_active = true;
  IF v_from_id IS NULL OR v_to_id IS NULL THEN
    RAISE EXCEPTION 'Currency code is missing or inactive: % -> %', p_from_currency_code, p_to_currency_code;
  END IF;

  SELECT exchange_rate INTO v_rate
  FROM public.company_exchange_rates
  WHERE company_id = p_company_id
    AND from_currency_id = v_from_id
    AND to_currency_id = v_to_id
    AND rate_type = COALESCE(NULLIF(trim(p_rate_type), ''), 'SPOT')
    AND effective_from <= v_at
    AND (effective_to IS NULL OR effective_to > v_at)
  ORDER BY effective_from DESC
  LIMIT 1;

  IF v_rate IS NULL THEN
    SELECT exchange_rate INTO v_rate
    FROM public.company_exchange_rates
    WHERE company_id = p_company_id
      AND from_currency_id = v_to_id
      AND to_currency_id = v_from_id
      AND rate_type = COALESCE(NULLIF(trim(p_rate_type), ''), 'SPOT')
      AND effective_from <= v_at
      AND (effective_to IS NULL OR effective_to > v_at)
    ORDER BY effective_from DESC
    LIMIT 1;
    IF v_rate IS NOT NULL AND v_rate > 0 THEN v_rate := 1 / v_rate; END IF;
  END IF;

  IF v_rate IS NULL OR v_rate <= 0 OR v_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'No valid historical exchange rate for company %: % -> % at %',
      p_company_id, p_from_currency_code, p_to_currency_code, v_at;
  END IF;
  RETURN v_rate;
END;
$function$


CREATE OR REPLACE FUNCTION public.calculate_journal_detail_base_currency()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_company_id uuid;
  v_base_code text;
  v_rate numeric;
  v_entry_date date;
  v_at timestamptz;
BEGIN
  SELECT company_id, date INTO v_company_id, v_entry_date
  FROM public.journal_entries WHERE id = NEW.entry_id;
  IF v_company_id IS NULL THEN
    RAISE EXCEPTION 'Journal entry % not found', NEW.entry_id;
  END IF;

  SELECT base_currency_code INTO v_base_code
  FROM public.company_settings WHERE company_id = v_company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;

  NEW.currency_code := upper(COALESCE(NULLIF(NEW.currency_code, ''), v_base_code));
  IF NEW.currency_code = upper(v_base_code) THEN
    NEW.exchange_rate := 1;
    NEW.base_currency_debit := COALESCE(NEW.debit, 0);
    NEW.base_currency_credit := COALESCE(NEW.credit, 0);
    RETURN NEW;
  END IF;

  v_at := (COALESCE(v_entry_date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';
  v_rate := private.resolve_company_exchange_rate(v_company_id, v_base_code, NEW.currency_code, v_at, 'SPOT');

  NEW.exchange_rate := v_rate;
  NEW.base_currency_debit := COALESCE(NEW.debit, 0) / v_rate;
  NEW.base_currency_credit := COALESCE(NEW.credit, 0) / v_rate;
  RETURN NEW;
END;
$function$


CREATE OR REPLACE FUNCTION public.trg_process_cash_box_transaction()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_current_balance numeric;
  v_box_company_id uuid;
  v_at timestamptz;
BEGIN
  NEW.amount := ABS(NEW.amount);
  SELECT company_id, COALESCE(base_currency_balance, 0)
    INTO v_box_company_id, v_current_balance
  FROM public.cash_boxes
  WHERE id = NEW.cash_box_id
  FOR UPDATE;

  IF v_box_company_id IS NULL OR v_box_company_id IS DISTINCT FROM NEW.company_id THEN
    RAISE EXCEPTION 'Cash box does not belong to the transaction company';
  END IF;

  SELECT base_currency_code INTO v_base_code
  FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;

  v_currency_code := upper(COALESCE(NULLIF(NEW.currency_code, ''), v_base_code));
  v_at := COALESCE(NEW.created_at, now());

  IF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  NEW.currency_code := v_currency_code;
  NEW.exchange_rate := v_rate;
  NEW.base_currency_amount := NEW.amount / v_rate;
  NEW.balance_before := v_current_balance;

  IF NEW.transaction_type = 'receipt' THEN
    NEW.balance_after := v_current_balance + NEW.base_currency_amount;
  ELSE
    NEW.balance_after := v_current_balance - NEW.base_currency_amount;
  END IF;

  UPDATE public.cash_boxes
  SET base_currency_balance = NEW.balance_after, updated_at = now()
  WHERE id = NEW.cash_box_id;

  RETURN NEW;
END;
$function$


CREATE OR REPLACE FUNCTION public.set_purchase_base_currency_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  v_currency_code := upper(COALESCE(NULLIF(NEW.currency, ''), v_base_code));
  v_at := (COALESCE(NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := upper(COALESCE(NULLIF(NEW.original_currency_code, ''), v_currency_code));
  IF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;
  NEW.exchange_rate := v_rate;

  IF TG_OP = 'INSERT' OR NEW.subtotal IS DISTINCT FROM OLD.subtotal OR NEW.original_subtotal IS NULL THEN
    NEW.original_subtotal := COALESCE(NEW.subtotal, 0);
  END IF;
  IF TG_OP = 'INSERT' OR NEW.tax_amount IS DISTINCT FROM OLD.tax_amount OR NEW.original_tax_amount IS NULL THEN
    NEW.original_tax_amount := COALESCE(NEW.tax_amount, 0);
  END IF;
  IF TG_OP = 'INSERT' OR NEW.discount_amount IS DISTINCT FROM OLD.discount_amount OR NEW.original_discount_amount IS NULL THEN
    NEW.original_discount_amount := COALESCE(NEW.discount_amount, 0);
  END IF;
  IF TG_OP = 'INSERT' OR NEW.bonus_amount IS DISTINCT FROM OLD.bonus_amount OR NEW.original_bonus_amount IS NULL THEN
    NEW.original_bonus_amount := COALESCE(NEW.bonus_amount, 0);
  END IF;
  IF TG_OP = 'INSERT' OR NEW.total_amount IS DISTINCT FROM OLD.total_amount OR NEW.original_total_amount IS NULL THEN
    NEW.original_total_amount := COALESCE(NEW.total_amount, 0);
  END IF;

  NEW.base_currency_subtotal := NEW.original_subtotal / v_rate;
  NEW.base_currency_tax_amount := NEW.original_tax_amount / v_rate;
  NEW.base_currency_discount_amount := NEW.original_discount_amount / v_rate;
  NEW.base_currency_bonus_amount := NEW.original_bonus_amount / v_rate;
  NEW.base_currency_total_amount := NEW.original_total_amount / v_rate;
  NEW.base_currency_paid_amount := COALESCE(NEW.paid_amount, 0) / v_rate;
  NEW.base_currency_remaining_amount := COALESCE(NEW.remaining_amount, 0) / v_rate;
  RETURN NEW;
END;
$function$


CREATE OR REPLACE FUNCTION public.set_sales_invoice_base_currency_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  v_currency_code := upper(COALESCE(NULLIF(NEW.currency, ''), NULLIF(NEW.currency_code, ''), NULLIF(NEW.original_currency_code, ''), v_base_code));
  v_at := (COALESCE(NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  NEW.currency := v_currency_code;
  NEW.currency_code := v_currency_code;
  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := v_currency_code;

  IF TG_OP = 'INSERT' OR NEW.total_amount IS DISTINCT FROM OLD.total_amount OR NEW.original_amount IS NULL THEN
    NEW.original_amount := COALESCE(NEW.total_amount, 0);
  END IF;

  IF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  NEW.exchange_rate := v_rate;
  NEW.exchange_rate_snapshot := v_rate;
  NEW.base_currency_amount := NEW.original_amount / v_rate;
  RETURN NEW;
END;
$function$


CREATE OR REPLACE FUNCTION public.set_voucher_base_currency_snapshot()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  v_currency_code := upper(COALESCE(NULLIF(NEW.currency, ''), v_base_code));
  v_at := (COALESCE(NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := v_currency_code;
  IF TG_OP = 'INSERT' OR NEW.amount IS DISTINCT FROM OLD.amount OR NEW.original_amount IS NULL THEN
    NEW.original_amount := COALESCE(NEW.amount, 0);
  END IF;

  IF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  NEW.exchange_rate := v_rate;
  NEW.base_currency_amount := NEW.original_amount / v_rate;
  RETURN NEW;
END;
$function$


CREATE OR REPLACE FUNCTION public.calculate_base_currency_amount()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'private', 'pg_temp'
AS $function$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_original_code text;
  v_rate numeric;
  v_original_rate numeric;
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code
  FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;

  v_currency_code := upper(COALESCE(NULLIF(NEW.currency_code, ''), NULLIF(NEW.original_currency_code, ''), v_base_code));
  v_original_code := upper(COALESCE(NULLIF(NEW.original_currency_code, ''), v_currency_code));
  v_at := (COALESCE(NEW.payment_date, NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  NEW.currency_code := v_currency_code;
  NEW.original_currency_code := v_original_code;

  IF TG_OP = 'INSERT' THEN
    NEW.original_amount := COALESCE(NEW.original_amount, NEW.amount);
  ELSIF NEW.amount IS DISTINCT FROM OLD.amount THEN
    NEW.original_amount := COALESCE(NEW.original_amount, NEW.amount);
  ELSIF NEW.original_amount IS NULL THEN
    NEW.original_amount := NEW.amount;
  END IF;

  IF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  IF v_original_code = upper(v_base_code) THEN
    v_original_rate := 1;
  ELSIF NEW.original_exchange_rate IS NULL OR NEW.original_exchange_rate <= 0 OR NEW.original_exchange_rate = 1 THEN
    v_original_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_original_code, v_at, 'SPOT');
  ELSE
    v_original_rate := NEW.original_exchange_rate;
  END IF;

  NEW.exchange_rate := v_rate;
  NEW.original_exchange_rate := v_original_rate;
  NEW.base_currency_amount := COALESCE(NEW.amount, 0) / v_rate;
  RETURN NEW;
END;
$function$

GRANT EXECUTE ON FUNCTION private.resolve_company_exchange_rate(uuid,text,text,timestamptz,text) TO authenticated, service_role;

DROP TRIGGER IF EXISTS trg_auto_calc_cash_box ON public.cash_box_transactions;
CREATE TRIGGER trg_auto_calc_cash_box BEFORE INSERT ON public.cash_box_transactions FOR EACH ROW EXECUTE FUNCTION trg_process_cash_box_transaction();

DROP TRIGGER IF EXISTS trigger_calculate_journal_detail_base_currency ON public.journal_details;
CREATE TRIGGER trigger_calculate_journal_detail_base_currency BEFORE INSERT OR UPDATE OF entry_id, debit, credit, currency_code, exchange_rate ON public.journal_details FOR EACH ROW EXECUTE FUNCTION calculate_journal_detail_base_currency();

DROP TRIGGER IF EXISTS trigger_calculate_base_currency ON public.payments;
CREATE TRIGGER trigger_calculate_base_currency BEFORE INSERT OR UPDATE OF amount, currency_code, exchange_rate, original_amount, original_currency_code, original_exchange_rate, company_id, date, payment_date ON public.payments FOR EACH ROW EXECUTE FUNCTION calculate_base_currency_amount();

DROP TRIGGER IF EXISTS trg_purchase_base_currency_snapshot ON public.purchases;
CREATE TRIGGER trg_purchase_base_currency_snapshot BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, subtotal, tax_amount, discount_amount, bonus_amount, total_amount, paid_amount, remaining_amount, original_subtotal, original_tax_amount, original_discount_amount, original_bonus_amount, original_total_amount ON public.purchases FOR EACH ROW EXECUTE FUNCTION set_purchase_base_currency_snapshot();

DROP TRIGGER IF EXISTS trg_sales_invoice_base_currency_snapshot ON public.sales_invoices;
CREATE TRIGGER trg_sales_invoice_base_currency_snapshot BEFORE INSERT OR UPDATE OF company_id, currency, currency_code, exchange_rate, exchange_rate_snapshot, total_amount, original_amount, date ON public.sales_invoices FOR EACH ROW EXECUTE FUNCTION set_sales_invoice_base_currency_snapshot();

DROP TRIGGER IF EXISTS trg_payment_voucher_base_currency_snapshot ON public.payment_vouchers;
CREATE TRIGGER trg_payment_voucher_base_currency_snapshot BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, amount, date ON public.payment_vouchers FOR EACH ROW EXECUTE FUNCTION set_voucher_base_currency_snapshot();

DROP TRIGGER IF EXISTS trg_receipt_voucher_base_currency_snapshot ON public.receipt_vouchers;
CREATE TRIGGER trg_receipt_voucher_base_currency_snapshot BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, amount, date ON public.receipt_vouchers FOR EACH ROW EXECUTE FUNCTION set_voucher_base_currency_snapshot();
