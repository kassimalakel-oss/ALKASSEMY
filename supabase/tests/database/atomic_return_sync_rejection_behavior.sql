-- Negative-path behavioral tests for atomic return synchronization.
-- These tests exercise RPC rejection boundaries before any business write.
-- All fixtures are rolled back in the disposable CI database.

BEGIN;

DO $test$
DECLARE
  v_actor uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa31';
  v_company uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb31';
  v_sales_operation uuid := 'cccccccc-cccc-4ccc-8ccc-cccccccccc31';
  v_purchase_operation uuid := 'dddddddd-dddd-4ddd-8ddd-dddddddddd31';
  v_payload jsonb;
  v_count integer;
BEGIN
  -- The negative-path assertions require only a company FK target. The
  -- schema-only CI database has no currency seed rows, so isolate this fixture
  -- from the production company-currency bootstrap trigger.
  ALTER TABLE public.companies
    DISABLE TRIGGER trg_initialize_company_currency_settings;
  INSERT INTO public.companies(id,name)
  VALUES (v_company,'Atomic return rejection test');
  ALTER TABLE public.companies
    ENABLE TRIGGER trg_initialize_company_currency_settings;

  -- Unauthenticated callers are rejected before payload processing.
  PERFORM set_config('request.jwt.claim.sub','',true);
  PERFORM set_config('request.jwt.claims','{}',true);
  BEGIN
    PERFORM public.sync_sales_return_create_v1(v_sales_operation,'{}'::jsonb);
    RAISE EXCEPTION 'Unauthenticated sales return call was accepted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- Authenticated callers cannot submit an empty/malformed document.
  PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);
  BEGIN
    PERFORM public.sync_purchase_return_create_v1(v_purchase_operation,'{}'::jsonb);
    RAISE EXCEPTION 'Malformed purchase return payload was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    NULL;
  END;

  -- No user_profiles row exists for this actor: both RPCs must deny access.
  v_payload := jsonb_build_object(
    'header',jsonb_build_object(
      'company_id',v_company,
      'branch_id','11111111-1111-4111-8111-111111111131',
      'warehouse_id','22222222-2222-4222-8222-222222222231',
      'party_id','33333333-3333-4333-8333-333333333331',
      'original_invoice_id','44444444-4444-4444-8444-444444444431',
      'purchase_id','55555555-5555-4555-8555-555555555531',
      'period_id','66666666-6666-4666-8666-666666666631',
      'created_by',v_actor,
      'return_date',current_date,
      'currency','YER',
      'exchange_rate',1
    ),
    'items',jsonb_build_array(jsonb_build_object(
      'source_item_id','77777777-7777-4777-8777-777777777731',
      'product_id','88888888-8888-4888-8888-888888888831',
      'product_name','authorization fixture',
      'quantity',1,'unit_price',10,'discount_amount',0,'tax_amount',0,'total',10
    ))
  );

  BEGIN
    PERFORM public.sync_sales_return_create_v1(v_sales_operation,v_payload);
    RAISE EXCEPTION 'Caller without user_profiles row was authorized';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.sync_purchase_return_create_v1(v_purchase_operation,v_payload);
    RAISE EXCEPTION 'Caller without user_profiles row was authorized for purchase returns';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- Rejected requests must not leave inbox, document, stock or journal side effects.
  SELECT count(*) INTO v_count FROM public.offline_operation_inbox
  WHERE operation_id IN (v_sales_operation,v_purchase_operation);
  IF v_count <> 0 THEN RAISE EXCEPTION 'Rejected requests left inbox rows: %',v_count; END IF;

  SELECT count(*) INTO v_count FROM public.sales_returns
  WHERE company_id=v_company AND created_by=v_actor;
  IF v_count <> 0 THEN RAISE EXCEPTION 'Rejected sales request left a return header'; END IF;

  SELECT count(*) INTO v_count FROM public.purchase_returns
  WHERE company_id=v_company AND created_by=v_actor;
  IF v_count <> 0 THEN RAISE EXCEPTION 'Rejected purchase request left a return header'; END IF;

  SELECT count(*) INTO v_count FROM public.stock_movements
  WHERE company_id=v_company AND created_by=v_actor;
  IF v_count <> 0 THEN RAISE EXCEPTION 'Rejected request left stock movements'; END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='journal_entries'
      AND column_name='created_by'
  ) THEN
    EXECUTE 'SELECT count(*) FROM public.journal_entries WHERE company_id=$1 AND created_by=$2'
      INTO v_count USING v_company,v_actor;
    IF v_count <> 0 THEN RAISE EXCEPTION 'Rejected request left journal entries'; END IF;
  END IF;
END
$test$;

ROLLBACK;

SELECT 'atomic return synchronization rejection/side-effect tests: PASS' AS result;
