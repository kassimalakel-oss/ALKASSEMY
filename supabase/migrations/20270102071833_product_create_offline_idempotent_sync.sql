CREATE OR REPLACE FUNCTION public.sync_product_create_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','extensions','private','pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_company_id uuid := NULLIF(p_payload->'product'->>'company_id','')::uuid;
  v_product_id uuid := NULLIF(p_payload->'product'->>'id','')::uuid;
  v_hash text;
  v_inserted integer;
  v_inbox public.offline_operation_inbox%ROWTYPE;
  v_product jsonb;
  v_result jsonb;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لمزامنة الصنف';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL OR jsonb_typeof(p_payload)<>'object'
     OR jsonb_typeof(p_payload->'product')<>'object'
     OR v_company_id IS NULL OR v_product_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات إنشاء الصنف غير مكتملة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.user_profiles up
    WHERE up.id=v_user_id AND up.company_id=v_company_id
      AND up.is_active IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='لا يملك المستخدم صلاحية إنشاء صنف لهذه الشركة';
  END IF;

  v_hash := md5(p_payload::text);
  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,'product.create',v_hash,'processing',v_user_id
  ) ON CONFLICT(operation_id) DO NOTHING;
  GET DIAGNOSTICS v_inserted=ROW_COUNT;

  IF v_inserted=0 THEN
    SELECT * INTO v_inbox FROM public.offline_operation_inbox
    WHERE operation_id=p_operation_id FOR UPDATE;
    IF v_inbox.company_id IS DISTINCT FROM v_company_id
       OR v_inbox.operation_type IS DISTINCT FROM 'product.create'
       OR v_inbox.payload_hash IS DISTINCT FROM v_hash
       OR v_inbox.created_by IS DISTINCT FROM v_user_id THEN
      RAISE EXCEPTION USING ERRCODE='23505', MESSAGE='معرّف مزامنة الصنف مستخدم ببيانات مختلفة';
    END IF;
    IF v_inbox.status='completed' THEN
      RETURN COALESCE(v_inbox.result,'{}'::jsonb) || jsonb_build_object('duplicate',true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='إنشاء الصنف قيد المعالجة؛ أعد المحاولة';
  END IF;

  v_product := public.create_product_with_opening_stocks_v2(
    p_payload->'product',
    COALESCE(p_payload->'openings','[]'::jsonb),
    p_payload->'batch',
    v_user_id
  );
  v_result := jsonb_build_object(
    'success',true,
    'duplicate',false,
    'product_id',v_product->>'id',
    'product_code',v_product->>'code',
    'product',v_product
  );
  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id AND created_by=v_user_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_product_create_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_product_create_v1(uuid,jsonb) TO authenticated;