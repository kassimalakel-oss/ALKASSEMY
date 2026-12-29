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

  v_old := $old$    WHERE p.customer_id=p_customer_id AND p.company_id=p_company_id
    LIMIT 1;$old$;
  v_new := $new$    WHERE p.customer_id=p_customer_id AND p.company_id=p_company_id
      AND (
        p.party_type='customer'
        OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
      )
    LIMIT 1;$new$;
  IF position(v_old IN v_sale_definition)=0 THEN
    RAISE EXCEPTION 'pos_sale_customer_role_guard_patch_not_found';
  END IF;
  v_sale_definition := replace(v_sale_definition,v_old,v_new);
  EXECUTE v_sale_definition;

  SELECT pg_get_functiondef(
    'public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)'::regprocedure
  ) INTO v_return_definition;

  v_old := $old$      AND COALESCE(p.is_active,false)
      AND (
        p.party_type='customer'
        OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
      )
    LIMIT 1;$old$;
  v_new := $new$    LIMIT 1;$new$;
  IF position(v_old IN v_return_definition)=0 THEN
    RAISE EXCEPTION 'pos_return_historical_customer_mapping_patch_not_found';
  END IF;
  v_return_definition := replace(v_return_definition,v_old,v_new);
  EXECUTE v_return_definition;
END
$migration$;