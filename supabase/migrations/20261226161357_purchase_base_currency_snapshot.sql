ALTER TABLE public.purchases
  ADD COLUMN IF NOT EXISTS base_currency_code varchar(3);

UPDATE public.purchases p
SET base_currency_code = cs.base_currency_code
FROM public.company_settings cs
WHERE cs.company_id = p.company_id
  AND p.base_currency_code IS NULL;

CREATE OR REPLACE FUNCTION public.set_purchase_base_currency_snapshot()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $$
DECLARE
  v_base_code text;
BEGIN
  SELECT cs.base_currency_code INTO v_base_code
  FROM public.company_settings cs
  WHERE cs.company_id = NEW.company_id;

  IF v_base_code IS NULL OR btrim(v_base_code) = '' THEN
    RAISE EXCEPTION 'Company base currency is not configured';
  END IF;

  NEW.base_currency_code := upper(v_base_code);
  NEW.original_currency_code := upper(COALESCE(NULLIF(NEW.original_currency_code, ''), NEW.currency, v_base_code));

  IF upper(COALESCE(NEW.currency, v_base_code)) = upper(v_base_code) THEN
    NEW.exchange_rate := 1;
  ELSIF NEW.exchange_rate IS NULL OR NEW.exchange_rate <= 0 OR
        NEW.exchange_rate::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION 'A valid transaction exchange-rate snapshot is required';
  END IF;

  NEW.original_subtotal := COALESCE(NEW.original_subtotal, NEW.subtotal, 0);
  NEW.original_tax_amount := COALESCE(NEW.original_tax_amount, NEW.tax_amount, 0);
  NEW.original_discount_amount := COALESCE(NEW.original_discount_amount, NEW.discount_amount, 0);
  NEW.original_bonus_amount := COALESCE(NEW.original_bonus_amount, NEW.bonus_amount, 0);
  NEW.original_total_amount := COALESCE(NEW.original_total_amount, NEW.total_amount, 0);

  NEW.base_currency_subtotal := NEW.original_subtotal / NEW.exchange_rate;
  NEW.base_currency_tax_amount := NEW.original_tax_amount / NEW.exchange_rate;
  NEW.base_currency_discount_amount := NEW.original_discount_amount / NEW.exchange_rate;
  NEW.base_currency_bonus_amount := NEW.original_bonus_amount / NEW.exchange_rate;
  NEW.base_currency_total_amount := NEW.original_total_amount / NEW.exchange_rate;
  NEW.base_currency_paid_amount := COALESCE(NEW.paid_amount, 0) / NEW.exchange_rate;
  NEW.base_currency_remaining_amount := COALESCE(NEW.remaining_amount, 0) / NEW.exchange_rate;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_purchase_base_currency_snapshot ON public.purchases;
CREATE TRIGGER trg_purchase_base_currency_snapshot
BEFORE INSERT OR UPDATE OF company_id, currency, exchange_rate, subtotal,
  tax_amount, discount_amount, bonus_amount, total_amount, paid_amount,
  remaining_amount, original_subtotal, original_tax_amount,
  original_discount_amount, original_bonus_amount, original_total_amount
ON public.purchases
FOR EACH ROW
EXECUTE FUNCTION public.set_purchase_base_currency_snapshot();
