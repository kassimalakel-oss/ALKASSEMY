-- Restore invoice number allocation on databases where the legacy triggers were disabled.
-- Align global sequences first so re-enabling the triggers cannot issue a number
-- already present in existing sales or purchase documents.
DO $migration$
DECLARE
  v_purchase_max bigint;
  v_sales_max bigint;
  v_purchase_last bigint;
  v_sales_last bigint;
BEGIN
  IF to_regclass('public.purchase_invoice_number_seq') IS NULL
     OR to_regclass('public.sales_invoice_number_seq') IS NULL THEN
    RAISE EXCEPTION 'Invoice number sequences are missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.purchases'::regclass
      AND tgname='purchase_invoice_number_trigger'
      AND NOT tgisinternal
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.sales_invoices'::regclass
      AND tgname='sales_invoice_number_trigger'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Invoice number allocation triggers are missing';
  END IF;

  SELECT COALESCE(max((regexp_match(purchase_number,'([0-9]+)$'))[1]::bigint),0)
    INTO v_purchase_max
  FROM public.purchases
  WHERE purchase_number ~ '[0-9]+$';

  SELECT COALESCE(max((regexp_match(invoice_number,'([0-9]+)$'))[1]::bigint),0)
    INTO v_sales_max
  FROM public.sales_invoices
  WHERE invoice_number ~ '[0-9]+$';

  SELECT last_value INTO v_purchase_last FROM public.purchase_invoice_number_seq;
  SELECT last_value INTO v_sales_last FROM public.sales_invoice_number_seq;

  PERFORM setval(
    'public.purchase_invoice_number_seq'::regclass,
    GREATEST(COALESCE(v_purchase_last,0)+1,v_purchase_max+1,1),
    false
  );
  PERFORM setval(
    'public.sales_invoice_number_seq'::regclass,
    GREATEST(COALESCE(v_sales_last,0)+1,v_sales_max+1,1),
    false
  );
END
$migration$;

ALTER TABLE public.purchases ENABLE TRIGGER purchase_invoice_number_trigger;
ALTER TABLE public.sales_invoices ENABLE TRIGGER sales_invoice_number_trigger;
