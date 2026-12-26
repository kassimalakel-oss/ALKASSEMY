DO $contract$
BEGIN
  IF to_regprocedure('public.sync_sales_invoice_update_v1(uuid,jsonb)') IS NULL
     OR to_regprocedure('public.sync_sales_return_update_v1(uuid,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'Atomic sales revision RPCs are missing';
  END IF;
END;
$contract$;
