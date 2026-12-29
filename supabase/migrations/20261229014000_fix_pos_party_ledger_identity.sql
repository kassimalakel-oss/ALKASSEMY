DO $migration$
DECLARE
  v_sale_definition text;
  v_return_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure
  ) INTO v_sale_definition;

  v_old := $old$'party_id',p_customer_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,$old$;
  v_new := $new$'party_id',v_customer_party_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,$new$;
  IF position(v_old IN v_sale_definition)=0 THEN
    RAISE EXCEPTION 'pos_sale_customer_party_dimension_patch_not_found';
  END IF;
  v_sale_definition := replace(v_sale_definition,v_old,v_new);
  EXECUTE v_sale_definition;

  SELECT pg_get_functiondef(
    'public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)'::regprocedure
  ) INTO v_return_definition;

  v_old := $old$  v_is_cash boolean;$old$;
  v_new := $new$  v_is_cash boolean;
  v_customer_party_id uuid;$new$;
  IF position(v_old IN v_return_definition)=0 THEN
    RAISE EXCEPTION 'pos_return_customer_party_variable_patch_not_found';
  END IF;
  v_return_definition := replace(v_return_definition,v_old,v_new);

  v_old := $old$  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;$old$;
  v_new := $new$  IF v_original.customer_id IS NOT NULL THEN
    SELECT p.id INTO v_customer_party_id
    FROM public.parties p
    WHERE p.customer_id=v_original.customer_id
      AND p.company_id=p_company_id
      AND COALESCE(p.is_active,false)
      AND (
        p.party_type='customer'
        OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
      )
    LIMIT 1;
    IF v_customer_party_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23503',
        MESSAGE='ملف الطرف الموحد للعميل الأصلي غير موجود؛ أوقف ترحيل المرتجع للمراجعة';
    END IF;
  END IF;

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;$new$;
  IF position(v_old IN v_return_definition)=0 THEN
    RAISE EXCEPTION 'pos_return_customer_party_mapping_insertion_point_not_found';
  END IF;
  v_return_definition := replace(v_return_definition,v_old,v_new);

  v_old := $old$'party_id',CASE WHEN NOT v_is_cash THEN v_original.customer_id::text ELSE NULL END,$old$;
  v_new := $new$'party_id',CASE WHEN NOT v_is_cash THEN v_customer_party_id::text ELSE NULL END,$new$;
  IF position(v_old IN v_return_definition)=0 THEN
    RAISE EXCEPTION 'pos_return_customer_party_detail_patch_not_found';
  END IF;
  v_return_definition := replace(v_return_definition,v_old,v_new);

  v_old := $old$v_effective_cash_box,NULL,p_branch_id,v_original.customer_id,$old$;
  v_new := $new$v_effective_cash_box,NULL,p_branch_id,v_customer_party_id,$new$;
  IF position(v_old IN v_return_definition)=0 THEN
    RAISE EXCEPTION 'pos_return_customer_party_header_patch_not_found';
  END IF;
  v_return_definition := replace(v_return_definition,v_old,v_new);
  EXECUTE v_return_definition;
END
$migration$;