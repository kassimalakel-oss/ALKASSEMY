DO $test$
DECLARE v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.cancel_voucher_v1(text,uuid,text)'::regprocedure) INTO v_definition;
  IF position('role_permissions' in v_definition)=0
     OR position('public.permissions' in v_definition)=0
     OR position('receipt_vouchers' in v_definition)=0
     OR position('payment_vouchers' in v_definition)=0
     OR position('p.action=''cancel''' in v_definition)=0
     OR position('role_permissions' in v_definition) > position('offline_operation_inbox' in v_definition) THEN
    RAISE EXCEPTION 'Voucher cancellation RPC is missing role-based module.action authorization';
  END IF;
END
$test$;
SELECT 'voucher cancellation permission contract: PASS' AS result;
