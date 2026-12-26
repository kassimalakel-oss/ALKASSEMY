-- Currency codes omitted by a client now inherit the owning company's base
-- currency (or the parent cashbox/document currency). Explicit foreign
-- currencies are preserved. Historical rows are never rewritten.
ALTER TABLE public.cash_box_transactions ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.cash_boxes
  ALTER COLUMN currency_code DROP DEFAULT,
  ALTER COLUMN company_currency_code DROP DEFAULT;
ALTER TABLE public.company_branches ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.employees ALTER COLUMN salary_currency DROP DEFAULT;
ALTER TABLE public.invoices ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.journal_details ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.journal_entries ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.ledger_entries ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.opening_stock ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.parties ALTER COLUMN preferred_currency_code DROP DEFAULT;
ALTER TABLE public.payment_transactions ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.payment_vouchers ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.payments ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.pos_returns ALTER COLUMN currency_code DROP DEFAULT;
ALTER TABLE public.pos_transaction_items ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.pos_transactions
  ALTER COLUMN currency_code DROP DEFAULT,
  ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.purchase_returns ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.purchases ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.receipt_vouchers ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.sales_invoices ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.sales_returns ALTER COLUMN currency DROP DEFAULT;
ALTER TABLE public.wallet_payments ALTER COLUMN currency DROP DEFAULT;

CREATE OR REPLACE FUNCTION private.apply_company_currency_defaults()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'private', 'pg_temp'
SET row_security TO 'off'
AS $function$
DECLARE
  v_row jsonb;
  v_company_id uuid;
  v_cash_box_id uuid;
  v_branch_id uuid;
  v_currency_code text;
  v_parent_currency text;
  v_column text;
BEGIN
  v_row := to_jsonb(NEW);

  IF TG_TABLE_NAME = 'journal_details' THEN
    SELECT je.company_id,
           COALESCE(NULLIF(btrim(je.currency_code), ''),
                    NULLIF(btrim(je.currency), ''))
    INTO v_company_id, v_parent_currency
    FROM public.journal_entries je
    WHERE je.id = NULLIF(v_row ->> 'entry_id', '')::uuid;
  ELSIF TG_TABLE_NAME = 'pos_transaction_items' THEN
    SELECT pt.company_id,
           COALESCE(NULLIF(btrim(pt.currency_code), ''),
                    NULLIF(btrim(pt.currency), ''))
    INTO v_company_id, v_parent_currency
    FROM public.pos_transactions pt
    WHERE pt.id = NULLIF(v_row ->> 'transaction_id', '')::uuid;
  ELSIF TG_TABLE_NAME = 'sales_invoice_items' THEN
    SELECT si.company_id
    INTO v_company_id
    FROM public.sales_invoices si
    WHERE si.id = NULLIF(v_row ->> 'invoice_id', '')::uuid;
  ELSE
    v_company_id := NULLIF(v_row ->> 'company_id', '')::uuid;
  END IF;

  IF v_company_id IS NULL THEN
    v_cash_box_id := NULLIF(v_row ->> 'cash_box_id', '')::uuid;
    IF v_cash_box_id IS NOT NULL THEN
      SELECT cb.company_id
      INTO v_company_id
      FROM public.cash_boxes cb
      WHERE cb.id = v_cash_box_id;
    END IF;
  END IF;

  IF v_company_id IS NULL THEN
    v_branch_id := NULLIF(v_row ->> 'branch_id', '')::uuid;
    IF v_branch_id IS NOT NULL THEN
      SELECT b.company_id
      INTO v_company_id
      FROM public.company_branches b
      WHERE b.id = v_branch_id;
    END IF;
  END IF;

  IF v_company_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(cur.code, NULLIF(cs.base_currency_code, ''), c.currency_code, 'YER')
  INTO v_currency_code
  FROM public.companies c
  LEFT JOIN public.company_settings cs ON cs.company_id = c.id
  LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
  WHERE c.id = v_company_id;

  IF v_currency_code IS NULL THEN
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'cash_box_transactions' THEN
    v_cash_box_id := NULLIF(v_row ->> 'cash_box_id', '')::uuid;
    SELECT NULLIF(btrim(cb.currency_code), '')
    INTO v_parent_currency
    FROM public.cash_boxes cb
    WHERE cb.id = v_cash_box_id
      AND cb.company_id = v_company_id;
    v_currency_code := COALESCE(v_parent_currency, v_currency_code);
  ELSIF v_parent_currency IS NOT NULL THEN
    v_currency_code := v_parent_currency;
  END IF;

  IF v_row ? 'currency_code' AND v_row ? 'currency' THEN
    IF NULLIF(btrim(v_row ->> 'currency_code'), '') IS NULL
       AND NULLIF(btrim(v_row ->> 'currency'), '') IS NOT NULL THEN
      v_row := jsonb_set(v_row, '{currency_code}', to_jsonb(v_row ->> 'currency'), true);
    ELSIF NULLIF(btrim(v_row ->> 'currency'), '') IS NULL
       AND NULLIF(btrim(v_row ->> 'currency_code'), '') IS NOT NULL THEN
      v_row := jsonb_set(v_row, '{currency}', to_jsonb(v_row ->> 'currency_code'), true);
    END IF;
  END IF;

  FOREACH v_column IN ARRAY ARRAY[
    'currency_code',
    'currency',
    'salary_currency',
    'preferred_currency_code',
    'company_currency_code',
    'purchase_price_currency_code',
    'cost_currency_code'
  ]
  LOOP
    IF v_row ? v_column
       AND NULLIF(btrim(v_row ->> v_column), '') IS NULL THEN
      v_row := jsonb_set(v_row, ARRAY[v_column], to_jsonb(v_currency_code), true);
    END IF;
  END LOOP;

  NEW := jsonb_populate_record(NEW, v_row);
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION private.apply_company_currency_defaults() FROM PUBLIC, anon, authenticated;

CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.cash_box_transactions FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.cash_boxes FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.company_branches FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.employees FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.invoices FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.journal_details FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.ledger_entries FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.opening_stock FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.parties FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.payment_transactions FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.payment_vouchers FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.payments FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.pos_returns FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.pos_transaction_items FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.pos_transactions FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.products FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.purchase_returns FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.purchases FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.receipt_vouchers FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.sales_invoice_items FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.sales_invoices FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.sales_returns FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
CREATE TRIGGER a_company_currency_defaults BEFORE INSERT ON public.wallet_payments FOR EACH ROW EXECUTE FUNCTION private.apply_company_currency_defaults();
