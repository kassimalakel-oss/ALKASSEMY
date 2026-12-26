DO $$
DECLARE v_count integer; v_distinct integer;
BEGIN
  SELECT count(*),count(DISTINCT result->>'voucher_number')
    INTO v_count,v_distinct
  FROM public.offline_operation_inbox
  WHERE operation_id IN (
    'f9999999-9999-4999-8999-999999999901',
    'f9999999-9999-4999-8999-999999999902'
  ) AND status='completed' AND operation_type='receipt_voucher.create';
  IF v_count<>2 OR v_distinct<>2 THEN
    RAISE EXCEPTION 'Concurrent voucher creation did not allocate two unique numbers: count %, distinct %',v_count,v_distinct;
  END IF;
END $$;
SELECT 'concurrent voucher number allocation tests: PASS' AS result;
