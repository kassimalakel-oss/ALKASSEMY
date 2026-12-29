-- Behavioral tests for atomic return synchronization idempotency.
-- Runs only in the disposable PostgreSQL service after the return sync migration.
-- All fixtures are rolled back; no production rows or policies are touched.

BEGIN;

DO $test$
DECLARE
  v_actor uuid := 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  v_company uuid := 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
  v_sales_operation uuid := 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  v_purchase_operation uuid := 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';
  v_payload jsonb := jsonb_build_object(
    'header', jsonb_build_object(
      'company_id', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
      'created_by', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
    ),
    'items', jsonb_build_array(jsonb_build_object(
      'source_item_id', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      'quantity', 1
    ))
  );
  v_result jsonb;
  v_count integer;
  v_hash text;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', v_actor::text, true);
  PERFORM set_config('request.jwt.claims',
    jsonb_build_object('sub',v_actor::text,'role','authenticated')::text, true);

  -- Audit actor FK targets auth.users; create an isolated fixture identity first.
  INSERT INTO auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data
  ) VALUES (
    '00000000-0000-0000-0000-000000000000', v_actor,
    'authenticated', 'authenticated', 'atomic-return-actor@example.test', '',
    now(), now(), now(),
    '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb
  ) ON CONFLICT (id) DO NOTHING;

  -- This test exercises inbox idempotency, not company-currency initialization.
  -- The schema-only CI restore intentionally has no currency seed rows, so bypass
  -- only the company currency bootstrap trigger for this disposable FK fixture.
  ALTER TABLE public.companies
    DISABLE TRIGGER trg_initialize_company_currency_settings;
  INSERT INTO public.companies(id,name) VALUES (v_company,'Atomic return sync test');
  ALTER TABLE public.companies
    ENABLE TRIGGER trg_initialize_company_currency_settings;
  v_hash := md5(v_payload::text);

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,result,created_by,completed_at
  ) VALUES (
    v_sales_operation,v_company,'sales_return.create',v_hash,'completed',
    jsonb_build_object('success',true,'return_id','11111111-1111-4111-8111-111111111111',
      'return_number','SR-TEST-1','duplicate',false),
    v_actor,now()
  );

  v_result := public.sync_sales_return_create_v1(v_sales_operation,v_payload);
  IF COALESCE((v_result->>'success')::boolean,false) IS NOT TRUE
     OR COALESCE((v_result->>'duplicate')::boolean,false) IS NOT TRUE
     OR v_result->>'return_number' <> 'SR-TEST-1' THEN
    RAISE EXCEPTION 'Completed sales retry did not return the cached result: %',v_result;
  END IF;

  SELECT count(*) INTO v_count FROM public.offline_operation_inbox
  WHERE operation_id=v_sales_operation;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Completed sales retry duplicated the inbox record';
  END IF;

  BEGIN
    PERFORM public.sync_sales_return_create_v1(
      v_sales_operation,
      v_payload || jsonb_build_object('tampered',true)
    );
    RAISE EXCEPTION 'Payload mismatch was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    NULL;
  END;

  SELECT count(*) INTO v_count FROM public.offline_operation_inbox
  WHERE operation_id=v_sales_operation AND payload_hash=v_hash AND status='completed';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Payload mismatch changed the original completed operation';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    v_purchase_operation,v_company,'purchase_return.create',v_hash,'processing',v_actor
  );

  BEGIN
    PERFORM public.sync_purchase_return_create_v1(v_purchase_operation,v_payload);
    RAISE EXCEPTION 'An in-progress purchase operation was unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '40001' THEN
    NULL;
  END;

  SELECT count(*) INTO v_count FROM public.offline_operation_inbox
  WHERE operation_id=v_purchase_operation AND status='processing';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Retry changed or duplicated the in-progress purchase operation';
  END IF;
END
$test$;

ROLLBACK;

SELECT 'atomic return synchronization behavioral idempotency tests: PASS' AS result;
