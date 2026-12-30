-- Reassert the purchase revision UoM payload binding after all later function rewrites.
-- The persistence loop must resolve and persist the selected-unit snapshot from
-- its own JSON line, never from the reversal-journal payload variable.
BEGIN;

DO $patch$
DECLARE
  v_definition text;
  v_patched text;
  v_marker text := 'DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;';
  v_marker_pos integer;
  v_after_delete text;
  v_loop_pos integer;
  v_start integer;
  v_end integer;
  v_loop text;
  v_loop_token text;
BEGIN
  SELECT pg_get_functiondef(
    'public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure
  ) INTO v_definition;

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Purchase invoice update RPC was not found';
  END IF;

  v_marker_pos := strpos(v_definition,v_marker);
  IF v_marker_pos=0 THEN
    RAISE EXCEPTION 'Could not locate purchase revision line replacement';
  END IF;
  v_after_delete := substr(v_definition,v_marker_pos+length(v_marker));

  IF strpos(v_after_delete,'FOR v_line_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP')>0 THEN
    v_loop_token := 'FOR v_line_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP';
  ELSE
    v_loop_token := 'FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP';
  END IF;

  v_loop_pos := strpos(v_after_delete,v_loop_token);
  IF v_loop_pos=0 THEN
    RAISE EXCEPTION 'Could not locate purchase revision persistence loop';
  END IF;
  v_start := v_marker_pos+length(v_marker)+v_loop_pos-1;
  v_end := strpos(substr(v_definition,v_start),'END LOOP;');
  IF v_end=0 THEN
    RAISE EXCEPTION 'Could not locate end of purchase revision persistence loop';
  END IF;
  v_end := v_start+v_end+length('END LOOP;')-2;
  v_loop := substr(v_definition,v_start,v_end-v_start+1);

  -- Rename only the standalone JSON variable; preserve v_item_discount_* names.
  v_loop := regexp_replace(
    v_loop,
    '(^|[^[:alnum:]_])v_item([^[:alnum:]_]|$)',
    E'\\1v_line_item\\2',
    'g'
  );
  IF position('FOR v_line_item IN' IN v_loop)=0
     OR position('resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_line_item)' IN v_loop)=0
     OR position('v_uom.selected_unit_id' IN v_loop)=0
     OR position('v_uom.selected_quantity' IN v_loop)=0 THEN
    RAISE EXCEPTION 'Purchase revision loop does not bind and persist the selected UoM snapshot from its line payload';
  END IF;

  v_patched := overlay(
    v_definition PLACING v_loop FROM v_start FOR (v_end-v_start+1)
  );
  IF position('v_line_item jsonb;' IN v_patched)=0 THEN
    v_patched := replace(
      v_patched,
      E'  v_item jsonb;\n',
      E'  v_item jsonb;\n  v_line_item jsonb;\n'
    );
  END IF;
  IF position('v_line_item jsonb;' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not declare the isolated purchase revision line variable';
  END IF;

  EXECUTE v_patched;
END;
$patch$;

COMMIT;
