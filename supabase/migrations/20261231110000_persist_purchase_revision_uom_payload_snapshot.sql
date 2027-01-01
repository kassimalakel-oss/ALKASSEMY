-- Persist the validated transaction-time UoM snapshot directly from the purchase line payload.
-- The resolver remains the authority for ownership and quantity/factor validation;
-- the INSERT must not depend on a mutable RECORD target after subsequent loop work.
BEGIN;

DO $patch$
DECLARE
  v_definition text;
  v_patched text;
  v_marker text := 'DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;';
  v_marker_pos integer;
  v_after_delete text;
  v_loop_token text;
  v_loop_pos integer;
  v_start integer;
  v_end integer;
  v_loop text;
  v_expected text := 'v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base';
  v_replacement text := 'NULLIF(v_line_item->>''selected_unit_id'','''')::uuid, NULLIF(BTRIM(v_line_item->>''selected_unit_name''),''''), NULLIF(v_line_item->>''selected_quantity'','''')::numeric, NULLIF(v_line_item->>''unit_factor_to_base'','''')::numeric';
BEGIN
  SELECT pg_get_functiondef(
    'public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure
  ) INTO v_definition;

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Purchase invoice update RPC was not found';
  END IF;

  v_marker_pos := strpos(v_definition,v_marker);
  IF v_marker_pos=0 THEN
    RAISE EXCEPTION 'Could not locate purchase revision item replacement';
  END IF;
  v_after_delete := substr(v_definition,v_marker_pos+length(v_marker));
  v_loop_token := 'FOR v_line_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP';
  v_loop_pos := strpos(v_after_delete,v_loop_token);
  IF v_loop_pos=0 THEN
    RAISE EXCEPTION 'Purchase revision persistence loop is not isolated from reversal payload';
  END IF;

  v_start := v_marker_pos+length(v_marker)+v_loop_pos-1;
  v_end := strpos(substr(v_definition,v_start),'END LOOP;');
  IF v_end=0 THEN
    RAISE EXCEPTION 'Could not locate end of purchase revision persistence loop';
  END IF;
  v_end := v_start+v_end+length('END LOOP;')-2;
  v_loop := substr(v_definition,v_start,v_end-v_start+1);

  IF strpos(v_loop,'resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_line_item)')=0 THEN
    RAISE EXCEPTION 'Purchase revision line payload is not validated by the UoM resolver';
  END IF;
  IF strpos(v_loop,v_expected)>0 THEN
    v_loop := replace(v_loop,v_expected,v_replacement);
  END IF;
  IF strpos(v_loop,v_replacement)=0 THEN
    RAISE EXCEPTION 'Could not bind persisted UoM snapshot columns to validated purchase line payload';
  END IF;

  v_patched := overlay(v_definition PLACING v_loop FROM v_start FOR (v_end-v_start+1));
  IF position('v_line_item jsonb;' IN v_patched)=0 THEN
    v_patched := replace(v_patched,E'  v_item jsonb;\n',E'  v_item jsonb;\n  v_line_item jsonb;\n');
  END IF;
  IF position('v_line_item jsonb;' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Purchase revision line variable declaration is missing';
  END IF;

  EXECUTE v_patched;
END;
$patch$;

COMMIT;
