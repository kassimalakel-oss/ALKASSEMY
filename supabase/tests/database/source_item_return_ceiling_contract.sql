DO $test$
DECLARE
  v_count integer;
  v_definition text;
  v_trigger_definition text;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND NOT t.tgisinternal
    AND t.tgname IN (
      'trg_guard_sales_invoice_item_return_ceiling',
      'trg_guard_purchase_item_return_ceiling'
    );

  IF v_count <> 2 THEN
    RAISE EXCEPTION 'Expected both source-item return-ceiling triggers; found %', v_count;
  END IF;

  SELECT pg_get_functiondef(
    'public.guard_sales_invoice_item_return_ceiling()'::regprocedure
  ) INTO v_definition;

  IF position('sales_return_items' IN v_definition) = 0
     OR position('sales_returns' IN v_definition) = 0
     OR position('OLD.id' IN v_definition) = 0
     OR position('v_active_returned > 0' IN v_definition) = 0
     OR position('NEW.quantity IS NULL OR NEW.quantity < v_active_returned' IN v_definition) = 0
     OR position('cancelled' IN v_definition) = 0
     OR position('DELETE' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Sales source guard must count active linked returns and reject quantity reduction, source identity changes, and deletion';
  END IF;

  SELECT pg_get_functiondef(
    'public.guard_purchase_item_return_ceiling()'::regprocedure
  ) INTO v_definition;

  IF position('purchase_return_items' IN v_definition) = 0
     OR position('purchase_returns' IN v_definition) = 0
     OR position('OLD.id' IN v_definition) = 0
     OR position('v_active_returned > 0' IN v_definition) = 0
     OR position('NEW.quantity IS NULL OR NEW.quantity < v_active_returned' IN v_definition) = 0
     OR position('cancelled' IN v_definition) = 0
     OR position('DELETE' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Purchase source guard must count active linked returns and reject quantity reduction, source identity changes, and deletion';
  END IF;

  SELECT pg_get_triggerdef(t.oid) INTO v_trigger_definition
  FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND t.tgname = 'trg_guard_sales_invoice_item_return_ceiling';

  IF v_trigger_definition IS NULL
     OR position('DELETE' IN upper(v_trigger_definition)) = 0
     OR position('UPDATE' IN upper(v_trigger_definition)) = 0 THEN
    RAISE EXCEPTION 'Sales source guard must run on DELETE and UPDATE';
  END IF;

  SELECT pg_get_triggerdef(t.oid) INTO v_trigger_definition
  FROM pg_trigger t
  JOIN pg_class c ON c.oid = t.tgrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND t.tgname = 'trg_guard_purchase_item_return_ceiling';

  IF v_trigger_definition IS NULL
     OR position('DELETE' IN upper(v_trigger_definition)) = 0
     OR position('UPDATE' IN upper(v_trigger_definition)) = 0 THEN
    RAISE EXCEPTION 'Purchase source guard must run on DELETE and UPDATE';
  END IF;
END;
$test$;
