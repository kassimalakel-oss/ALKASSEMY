DO $test$
DECLARE
  v_definition text;
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_trigger
  WHERE NOT tgisinternal
    AND tgname IN (
      'trg_assign_sales_return_number',
      'trg_assign_purchase_return_number'
    );
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'Return number allocation triggers are missing';
  END IF;

  SELECT pg_get_functiondef('public.assign_sales_return_number()'::regprocedure)
    INTO v_definition;
  IF position('pg_advisory_xact_lock' IN v_definition) = 0
     OR position('sales-return-number:' IN v_definition) = 0
     OR position('SR-' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Sales return number allocation must be transaction-locked and company-scoped';
  END IF;

  SELECT pg_get_functiondef('public.assign_purchase_return_number()'::regprocedure)
    INTO v_definition;
  IF position('pg_advisory_xact_lock' IN v_definition) = 0
     OR position('purchase-return-number:' IN v_definition) = 0
     OR position('PR-' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Purchase return number allocation must be transaction-locked and company-scoped';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public'
      AND indexname='uq_sales_returns_company_number'
      AND indexdef ILIKE '%UNIQUE%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public'
      AND indexname='uq_purchase_returns_company_number'
      AND indexdef ILIKE '%UNIQUE%'
  ) THEN
    RAISE EXCEPTION 'Company-scoped unique return number indexes are missing';
  END IF;
END;
$test$;
