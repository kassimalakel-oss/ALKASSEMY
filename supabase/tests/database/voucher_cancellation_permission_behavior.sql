-- Verify separate receipt/payment role permissions in isolated PostgreSQL.
DO $test$
DECLARE
  v_company uuid := 'f2222222-2222-4222-8222-222222222222';
  v_branch uuid := 'f3333333-3333-4333-8333-333333333333';
  v_actor uuid := 'f9999999-9999-4999-8999-999999999991';
  v_role uuid; v_receipt_permission uuid; v_payment_permission uuid;
  v_receipt uuid := 'f9999999-9999-4999-8999-999999999992';
  v_payment uuid := 'f9999999-9999-4999-8999-999999999993';
  v_result jsonb;
BEGIN
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
  VALUES(v_actor,'authenticated','authenticated','voucher-permission-test@example.invalid','', '{}'::jsonb,'{}'::jsonb,now(),now())
  ON CONFLICT(id) DO NOTHING;
  -- The voucher currency snapshot trigger requires the company's base currency.
  -- This isolated fixture intentionally disables production currency bootstrap.
  INSERT INTO public.company_settings(company_id,company_name,base_currency_code,base_currency_name,base_currency_symbol)
  VALUES(v_company,'Voucher permission test','YER','Yemeni Rial','ر.ي')
  ON CONFLICT(company_id) DO UPDATE SET
    base_currency_code=EXCLUDED.base_currency_code,
    base_currency_name=EXCLUDED.base_currency_name,
    base_currency_symbol=EXCLUDED.base_currency_symbol;
  INSERT INTO public.roles(company_id,name,name_ar,description,is_system,is_active,created_at,updated_at)
  VALUES(v_company,'voucher_permission_test','اختبار صلاحية السندات','isolated permission test',false,true,now(),now())
  RETURNING id INTO v_role;
  INSERT INTO public.permissions(module,action,name,name_ar,description,is_active)
  VALUES('receipt_vouchers','cancel','receipt_vouchers.cancel','إلغاء سند قبض','test permission',true)
  RETURNING id INTO v_receipt_permission;
  INSERT INTO public.permissions(module,action,name,name_ar,description,is_active)
  VALUES('payment_vouchers','cancel','payment_vouchers.cancel','إلغاء سند صرف','test permission',true)
  RETURNING id INTO v_payment_permission;
  UPDATE public.user_profiles SET company_id=v_company,role='user',user_type='user',role_id=v_role,is_active=true
  WHERE id=v_actor;
  IF NOT FOUND THEN RAISE EXCEPTION 'Permission test user profile was not created'; END IF;
  INSERT INTO public.user_branches(user_id,company_id,branch_id,access_level)
  VALUES(v_actor,v_company,v_branch,'write');
  INSERT INTO public.receipt_vouchers(id,voucher_number,date,party_name,amount,payment_method,status,created_by,company_id,branch_id,currency,exchange_rate)
  VALUES(v_receipt,'RC-PERMISSION-TEST',current_date,'Permission test',1,'cash','draft',v_actor,v_company,v_branch,'YER',1);
  INSERT INTO public.payment_vouchers(id,voucher_number,date,party_name,amount,payment_method,status,created_by,company_id,branch_id,currency,exchange_rate)
  VALUES(v_payment,'PV-PERMISSION-TEST',current_date,'Permission test',1,'cash','draft',v_actor,v_company,v_branch,'YER',1);
  PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
  PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',v_actor::text,'role','authenticated')::text,true);
  BEGIN
    PERFORM public.cancel_voucher_v1('receipt',v_receipt,'must be denied without permission');
    RAISE EXCEPTION 'Receipt cancellation succeeded without receipt_vouchers.cancel';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;
  INSERT INTO public.role_permissions(role_id,permission_id) VALUES(v_role,v_receipt_permission);
  v_result:=public.cancel_voucher_v1('receipt',v_receipt,'authorized receipt cancellation');
  IF v_result->>'success'<>'true' THEN RAISE EXCEPTION 'Receipt cancellation failed with permission: %',v_result; END IF;
  BEGIN
    PERFORM public.cancel_voucher_v1('payment',v_payment,'must be denied without payment permission');
    RAISE EXCEPTION 'Payment cancellation succeeded with receipt permission only';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;
  INSERT INTO public.role_permissions(role_id,permission_id) VALUES(v_role,v_payment_permission);
  v_result:=public.cancel_voucher_v1('payment',v_payment,'authorized payment cancellation');
  IF v_result->>'success'<>'true' THEN RAISE EXCEPTION 'Payment cancellation failed with permission: %',v_result; END IF;
END
$test$;
SELECT 'voucher cancellation role permission behavior: PASS' AS result;
