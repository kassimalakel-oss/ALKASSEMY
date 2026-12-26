-- Authentication and rejection tests. No business rows are seeded or mutated.
BEGIN;
DO $$
DECLARE
  v_before bigint;
BEGIN
  SELECT count(*) INTO v_before FROM public.offline_operation_inbox;

  BEGIN
    PERFORM public.sync_receipt_voucher_create_v1(
      gen_random_uuid(),
      jsonb_build_object('header',jsonb_build_object('company_id',gen_random_uuid()))
    );
    RAISE EXCEPTION 'Unauthenticated receipt voucher creation unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.sync_payment_voucher_create_v1(
      gen_random_uuid(),
      jsonb_build_object('header',jsonb_build_object('company_id',gen_random_uuid()))
    );
    RAISE EXCEPTION 'Unauthenticated payment voucher creation unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.post_voucher_v1('receipt',gen_random_uuid(),gen_random_uuid());
    RAISE EXCEPTION 'Unauthenticated voucher posting unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.cancel_voucher_v1('payment',gen_random_uuid(),'test');
    RAISE EXCEPTION 'Unauthenticated voucher cancellation unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  IF (SELECT count(*) FROM public.offline_operation_inbox) <> v_before THEN
    RAISE EXCEPTION 'Rejected unauthenticated voucher calls left inbox side effects';
  END IF;
END;
$$;
ROLLBACK;
