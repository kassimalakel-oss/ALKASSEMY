CREATE OR REPLACE FUNCTION public.sync_product_category_upsert_v1(p_operation_id uuid,p_payload jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','extensions','private','pg_temp'
AS $function$
DECLARE
 v_user_id uuid:=auth.uid();
 v_profile_company_id uuid;
 v_company_id uuid:=NULLIF(p_payload->>'company_id','')::uuid;
 v_id uuid:=NULLIF(p_payload->>'id','')::uuid;
 v_parent_id uuid:=NULLIF(p_payload->>'parent_id','')::uuid;
 v_name text:=NULLIF(regexp_replace(btrim(p_payload->>'name'),'[[:space:]]+',' ','g'),'');
 v_hash text;
 v_inserted integer;
 v_inbox public.offline_operation_inbox%ROWTYPE;
 v_row public.product_categories%ROWTYPE;
 v_result jsonb;
BEGIN
 IF p_operation_id IS NULL OR p_payload IS NULL OR jsonb_typeof(p_payload)<>'object'
    OR v_company_id IS NULL OR v_id IS NULL OR v_name IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات مجموعة الأصناف غير مكتملة';
 END IF;
 IF v_user_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يجب تسجيل الدخول لمزامنة دليل الأصناف'; END IF;
 SELECT up.company_id INTO v_profile_company_id FROM public.user_profiles up
 WHERE up.id=v_user_id AND up.is_active IS DISTINCT FROM false;
 IF NOT FOUND OR v_profile_company_id IS DISTINCT FROM v_company_id THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='لا يملك المستخدم صلاحية مزامنة مجموعات هذه الشركة';
 END IF;
 IF v_parent_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.product_categories
   WHERE id=v_parent_id AND company_id=v_company_id AND is_active=true) THEN
  RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='المجموعة الرئيسية غير موجودة أو لا تتبع الشركة';
 END IF;
 v_hash:=md5(p_payload::text);
 INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
 VALUES(p_operation_id,v_company_id,'product_category.upsert',v_hash,'processing',v_user_id)
 ON CONFLICT(operation_id) DO NOTHING;
 GET DIAGNOSTICS v_inserted=ROW_COUNT;
 IF v_inserted=0 THEN
  SELECT * INTO v_inbox FROM public.offline_operation_inbox WHERE operation_id=p_operation_id FOR UPDATE;
  IF v_inbox.company_id IS DISTINCT FROM v_company_id OR v_inbox.operation_type IS DISTINCT FROM 'product_category.upsert'
    OR v_inbox.payload_hash IS DISTINCT FROM v_hash THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='تمت إعادة استخدام معرّف المزامنة بحمولة مختلفة';
  END IF;
  IF v_inbox.status='completed' THEN RETURN COALESCE(v_inbox.result,'{}'::jsonb)||jsonb_build_object('duplicate',true); END IF;
  RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='عملية مزامنة المجموعة قيد التنفيذ؛ أعد المحاولة';
 END IF;
 INSERT INTO public.product_categories(id,company_id,parent_id,name,is_active,last_sync_operation_id,updated_at)
 VALUES(v_id,v_company_id,v_parent_id,v_name,true,p_operation_id,now())
 ON CONFLICT(id) DO UPDATE SET parent_id=EXCLUDED.parent_id,name=EXCLUDED.name,
  is_active=EXCLUDED.is_active,last_sync_operation_id=EXCLUDED.last_sync_operation_id,updated_at=now()
 WHERE product_categories.company_id=EXCLUDED.company_id
 RETURNING * INTO v_row;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='معرّف المجموعة مستخدم في شركة أخرى'; END IF;
 v_result:=jsonb_build_object('success',true,'duplicate',false,'category_id',v_row.id,'name',v_row.name,
  'last_sync_operation_id',v_row.last_sync_operation_id,'updated_at',v_row.updated_at);
 UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now() WHERE operation_id=p_operation_id;
 RETURN v_result;
END;
$function$;
REVOKE ALL ON FUNCTION public.sync_product_category_upsert_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_product_category_upsert_v1(uuid,jsonb) TO authenticated;