DO $migration$
DECLARE
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure
  ) INTO v_definition;

  v_old := $old$    WHERE p.customer_id=p_customer_id AND p.company_id=p_company_id
      AND (
        p.party_type='customer'
        OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
      )
    LIMIT 1;$old$;
  v_new := $new$    WHERE p.customer_id=p_customer_id AND p.company_id=p_company_id
      AND COALESCE(p.is_active,false)
      AND (
        p.party_type='customer'
        OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
      )
    LIMIT 1;$new$;

  IF position(v_old IN v_definition)=0 THEN
    RAISE EXCEPTION 'pos_sale_active_customer_party_guard_patch_not_found';
  END IF;
  EXECUTE replace(v_definition,v_old,v_new);
END
$migration$;