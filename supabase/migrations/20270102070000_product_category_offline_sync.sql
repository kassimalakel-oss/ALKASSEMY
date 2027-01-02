ALTER TABLE public.product_categories ADD COLUMN IF NOT EXISTS last_sync_operation_id uuid NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_sync_operation ON public.product_categories(company_id,last_sync_operation_id) WHERE last_sync_operation_id IS NOT NULL;
CREATE OR REPLACE FUNCTION public.sync_product_category_upsert_v1(p_operation_id uuid,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'public','pg_temp' AS $function$
DECLARE
 v_id uuid:=NULLIF(p_payload->>'id','')::uuid;
 v_company_id uuid:=NULLIF(p_payload->>'company_id','')::uuid;
 v_parent_id uuid:=NULLIF(p_payload->>'parent_id','')::uuid;
 v_name text:=NULLIF(regexp_replace(btrim(p_payload->>'name'),'[[:space:]]+',' ','g'),'');
 v_row public.product_categories%ROWTYPE;
BEGIN
 IF v_id IS NULL OR v_company_id IS NULL OR v_name IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات مجموعة الأصناف غير مكتملة'; END IF;
 IF v_parent_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.product_categories WHERE id=v_parent_id AND company_id=v_company_id AND is_active=true) THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='المجموعة الرئيسية غير موجودة أو لا تتبع الشركة'; END IF;
 INSERT INTO public.product_categories(id,company_id,parent_id,name,is_active,last_sync_operation_id,updated_at)
 VALUES(v_id,v_company_id,v_parent_id,v_name,true,p_operation_id,now())
 ON CONFLICT(id) DO UPDATE SET parent_id=EXCLUDED.parent_id,name=EXCLUDED.name,is_active=EXCLUDED.is_active,last_sync_operation_id=EXCLUDED.last_sync_operation_id,updated_at=now()
 WHERE product_categories.company_id=EXCLUDED.company_id
 RETURNING * INTO v_row;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='معرّف المجموعة مستخدم في شركة أخرى'; END IF;
 RETURN jsonb_build_object('success',true,'category_id',v_row.id,'name',v_row.name,'last_sync_operation_id',v_row.last_sync_operation_id,'updated_at',v_row.updated_at);
END;$function$;
REVOKE ALL ON FUNCTION public.sync_product_category_upsert_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_product_category_upsert_v1(uuid,jsonb) TO authenticated;
