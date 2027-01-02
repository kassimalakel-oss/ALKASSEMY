ALTER TABLE public.payments
  ADD COLUMN IF NOT EXISTS original_exchange_rate numeric;

CREATE OR REPLACE FUNCTION public.calculate_base_currency_amount()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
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
$$;

DROP TRIGGER IF EXISTS trigger_calculate_base_currency ON public.payments;
CREATE TRIGGER trigger_calculate_base_currency
BEFORE INSERT OR UPDATE OF amount, currency_code, exchange_rate,
  original_amount, original_currency_code, original_exchange_rate,
  company_id, date, payment_date
ON public.payments
FOR EACH ROW EXECUTE FUNCTION public.calculate_base_currency_amount();

-- Refresh original snapshots when document amounts are edited.
CREATE OR REPLACE FUNCTION public.set_purchase_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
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
$$;

CREATE OR REPLACE FUNCTION public.set_sales_invoice_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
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
$$;

CREATE OR REPLACE FUNCTION public.set_voucher_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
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
$$;

ALTER TABLE public.sales_returns
  ADD COLUMN IF NOT EXISTS base_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_amount numeric,
  ADD COLUMN IF NOT EXISTS base_currency_amount numeric;

ALTER TABLE public.purchase_returns
  ADD COLUMN IF NOT EXISTS base_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_currency_code varchar(3),
  ADD COLUMN IF NOT EXISTS original_amount numeric,
  ADD COLUMN IF NOT EXISTS base_currency_amount numeric;

CREATE OR REPLACE FUNCTION public.set_sales_return_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_source_currency text;
  v_source_rate numeric;
  v_source_id uuid := COALESCE(NEW.original_invoice_id, NEW.invoice_id);
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  v_currency_code := upper(COALESCE(NULLIF(NEW.currency, ''), v_base_code));
  v_at := (COALESCE(NEW.return_date, NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  IF v_source_id IS NOT NULL THEN
    SELECT upper(COALESCE(currency, currency_code)), exchange_rate
      INTO v_source_currency, v_source_rate
    FROM public.sales_invoices
    WHERE id = v_source_id AND company_id = NEW.company_id;
  END IF;

  IF v_source_currency = v_currency_code AND v_source_rate IS NOT NULL AND v_source_rate > 0 THEN
    v_rate := v_source_rate;
  ELSIF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := v_currency_code;
  IF TG_OP = 'INSERT' OR NEW.total_amount IS DISTINCT FROM OLD.total_amount OR NEW.original_amount IS NULL THEN
    NEW.original_amount := COALESCE(NEW.total_amount, NEW.total, 0);
  END IF;
  NEW.exchange_rate := v_rate;
  NEW.base_currency_amount := NEW.original_amount / v_rate;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_purchase_return_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, private, pg_temp
AS $$
DECLARE
  v_base_code text;
  v_currency_code text;
  v_rate numeric;
  v_source_currency text;
  v_source_rate numeric;
  v_at timestamptz;
BEGIN
  SELECT base_currency_code INTO v_base_code FROM public.company_settings WHERE company_id = NEW.company_id;
  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN RAISE EXCEPTION 'Company base currency is not configured'; END IF;
  v_currency_code := upper(COALESCE(NULLIF(NEW.currency, ''), v_base_code));
  v_at := (COALESCE(NEW.return_date, NEW.date, CURRENT_DATE)::timestamp + interval '1 day' - interval '1 microsecond') AT TIME ZONE 'UTC';

  IF NEW.purchase_id IS NOT NULL THEN
    SELECT upper(currency), exchange_rate INTO v_source_currency, v_source_rate
    FROM public.purchases
    WHERE id = NEW.purchase_id AND company_id = NEW.company_id;
  END IF;

  IF v_source_currency = v_currency_code AND v_source_rate IS NOT NULL AND v_source_rate > 0 THEN
    v_rate := v_source_rate;
  ELSIF v_currency_code = upper(v_base_code) THEN
    v_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR NEW.exchange_rate = 1 THEN
    v_rate := private.resolve_company_exchange_rate(NEW.company_id, v_base_code, v_currency_code, v_at, 'SPOT');
  ELSE
    v_rate := NEW.exchange_rate;
  END IF;

  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := v_currency_code;
  IF TG_OP = 'INSERT' OR NEW.total_amount IS DISTINCT FROM OLD.total_amount OR NEW.total IS DISTINCT FROM OLD.total OR NEW.original_amount IS NULL THEN
    NEW.original_amount := COALESCE(NEW.total_amount, NEW.total, 0);
  END IF;
  NEW.exchange_rate := v_rate;
  NEW.base_currency_amount := NEW.original_amount / v_rate;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS zz_sales_return_currency_snapshot ON public.sales_returns;
CREATE TRIGGER zz_sales_return_currency_snapshot
BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, total_amount, total, return_date, date, invoice_id, original_invoice_id
ON public.sales_returns
FOR EACH ROW EXECUTE FUNCTION public.set_sales_return_base_currency_snapshot();

DROP TRIGGER IF EXISTS zz_purchase_return_currency_snapshot ON public.purchase_returns;
CREATE TRIGGER zz_purchase_return_currency_snapshot
BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, total_amount, total, return_date, date, purchase_id
ON public.purchase_returns
FOR EACH ROW EXECUTE FUNCTION public.set_purchase_return_base_currency_snapshot();
