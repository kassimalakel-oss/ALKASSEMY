-- Behavioral rejection tests for the atomic return cancellation RPC.
-- Uses only deliberately missing IDs: no business fixtures or production rows.
-- The surrounding transaction is rolled back in the disposable CI database.

BEGIN;

DO $test$
DECLARE
  v_missing_sales uuid := 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee41';
  v_missing_purchase uuid := 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeee42';
  v_actor uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa41';
  v_count integer;
BEGIN
  -- Unauthenticated requests must be rejected before reading or writing documents.
  PERFORM set_config('request.jwt.claim.sub','',true);
  PERFORM set_config('request.jwt.claims','{}',true);

  BEGIN
    PERFORM public.cancel_return_v1('sales',v_missing_sales,'unauthenticated');
    RAISE EXCEPTION 'Unauthenticated sales-return cancellation was accepted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.cancel_return_v1('purchase',v_missing_purchase,'unauthenticated');
    RAISE EXCEPTION 'Unauthenticated purchase-return cancellation was accepted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- Authenticated callers cannot pass an unsupported return kind.
  PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);

  BEGIN
    PERFORM public.cancel_return_v1('sales_and_purchase',v_missing_sales,'invalid kind');
    RAISE EXCEPTION 'Unsupported return kind was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- A valid kind with a missing ID must fail as not-found, without side effects.
  BEGIN
    PERFORM public.cancel_return_v1('sales',v_missing_sales,'missing sales return');
    RAISE EXCEPTION 'Missing sales return was unexpectedly cancelled';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.cancel_return_v1('purchase',v_missing_purchase,'missing purchase return');
    RAISE EXCEPTION 'Missing purchase return was unexpectedly cancelled';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  SELECT count(*) INTO v_count
  FROM public.offline_operation_inbox
  WHERE operation_id IN (v_missing_sales,v_missing_purchase);
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Rejected cancellation left inbox side effects: %',v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.sales_returns WHERE id=v_missing_sales;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Rejected cancellation unexpectedly created/changed a sales return';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.purchase_returns WHERE id=v_missing_purchase;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Rejected cancellation unexpectedly created/changed a purchase return';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.stock_movements
  WHERE reference_id IN (v_missing_sales,v_missing_purchase);
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Rejected cancellation left stock movements: %',v_count;
  END IF;
END
$test$;

ROLLBACK;

SELECT 'atomic return cancellation rejection/side-effect tests: PASS' AS result;
