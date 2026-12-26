DO $contract$
DECLARE
  v_definition text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='public.sales_returns'::regclass
      AND tgname='trg_lock_sales_invoice_for_return_creation'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Sales return creation must lock its source sales invoice';
  END IF;

  SELECT pg_get_functiondef('public.lock_sales_invoice_for_return_creation_v1()'::regprocedure)
    INTO v_definition;
  IF position('FOR UPDATE' IN upper(v_definition))=0
     OR position('sales_invoices' IN v_definition)=0 THEN
    RAISE EXCEPTION 'Sales return source invoice lock is missing';
  END IF;
END;
$contract$;
