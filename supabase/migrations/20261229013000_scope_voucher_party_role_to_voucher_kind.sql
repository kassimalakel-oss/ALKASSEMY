DO $migration$
DECLARE
  v_definition text;
  v_old text;
  v_new text;
BEGIN
  SELECT pg_get_functiondef(
    'public.sync_voucher_create_core_v1(uuid,jsonb,text)'::regprocedure
  ) INTO v_definition;

  v_old := $old$
    SELECT CASE WHEN p.party_type='supplier' OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
                THEN 'supplier' ELSE 'customer' END,
           p.customer_id,p.supplier_id
      INTO v_party_type,v_legacy_customer_id,v_legacy_supplier_id
    FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id AND COALESCE(p.is_active,false);
$old$;

  v_new := $new$
    SELECT CASE WHEN p_voucher_kind='payment' THEN 'supplier' ELSE 'customer' END,
           p.customer_id,p.supplier_id
      INTO v_party_type,v_legacy_customer_id,v_legacy_supplier_id
    FROM public.parties p
    WHERE p.id=v_party_id
      AND p.company_id=v_company_id
      AND COALESCE(p.is_active,false)
      AND (
        (p_voucher_kind='receipt' AND (
          p.party_type='customer'
          OR 'customer'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
        ))
        OR
        (p_voucher_kind='payment' AND (
          p.party_type='supplier'
          OR 'supplier'=ANY(COALESCE(p.roles,ARRAY[]::text[]))
        ))
      );
$new$;

  IF position(v_old IN v_definition)=0 THEN
    RAISE EXCEPTION 'party_role_scoped_voucher_patch_not_found';
  END IF;

  v_definition := replace(v_definition,v_old,v_new);
  EXECUTE v_definition;
END
$migration$;