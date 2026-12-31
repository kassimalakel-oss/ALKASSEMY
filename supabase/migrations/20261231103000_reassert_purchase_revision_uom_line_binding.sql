-- Reassert and restore the purchase revision UoM line binding after the
-- final purchase RPC rewrite. The resolver validates the submitted snapshot;
-- the following migration persists the validated values from the same line.
BEGIN;

DO $patch$
DECLARE
  v_definition text;
  v_patched text;
  v_marker text := 'DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;';
  v_marker_pos integer;
  v_after_delete text;
  v_loop_token text := 'FOR v_line_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP';
  v_loop_pos integer;
  v_start integer;
  v_end integer;
  v_loop text;
  v_product_assignment text := 'v_product_id:=NULLIF(v_line_item->>''product_id'','''')::uuid;';
  v_uom_call text := 'SELECT * INTO v_uom FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_line_item);';
  v_insert_columns text := 'tax_rate,tax_amount,total,created_at,expiry_date,cost_per_unit_base';
  v_insert_columns_with_uom text := 'tax_rate,tax_amount,total,created_at,expiry_date,cost_per_unit_base,selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base';
  v_insert_values text := 'NULLIF(v_line_item->>''expiry_date'','''')::date,v_cost_per_unit_base';
  v_insert_values_with_uom text := 'NULLIF(v_line_item->>''expiry_date'','''')::date,v_cost_per_unit_base,v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base';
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
  v_loop_pos := strpos(v_after_delete,v_loop_token);
  IF v_loop_pos=0 THEN
    RAISE EXCEPTION 'Could not locate isolated purchase revision persistence loop';
  END IF;
  v_start := v_marker_pos+length(v_marker)+v_loop_pos-1;
  v_end := strpos(substr(v_definition,v_start),'END LOOP;');
  IF v_end=0 THEN
    RAISE EXCEPTION 'Could not locate end of purchase revision persistence loop';
  END IF;
  v_end := v_start+v_end+length('END LOOP;')-2;
  v_loop := substr(v_definition,v_start,v_end-v_start+1);

  -- Be idempotent if this exact resolver and persistence contract is already present.
  IF strpos(v_loop,v_uom_call)>0
     AND strpos(v_loop,v_insert_columns_with_uom)>0
     AND strpos(v_loop,v_insert_values_with_uom)>0 THEN
    RETURN;
  END IF;

  IF strpos(v_loop,v_product_assignment)=0 THEN
    RAISE EXCEPTION 'Purchase revision product assignment changed; refusing an unsafe UoM patch';
  END IF;
  IF strpos(v_loop,v_uom_call)=0 THEN
    v_loop := replace(v_loop,v_product_assignment,v_product_assignment||E'\n    '||v_uom_call);
  END IF;

  IF strpos(v_loop,v_insert_columns_with_uom)=0 THEN
    IF strpos(v_loop,v_insert_columns)=0 THEN
      RAISE EXCEPTION 'Purchase revision INSERT columns changed; refusing an unsafe UoM patch';
    END IF;
    v_loop := replace(v_loop,v_insert_columns,v_insert_columns_with_uom);
  END IF;
  IF strpos(v_loop,v_insert_values_with_uom)=0 THEN
    IF strpos(v_loop,v_insert_values)=0 THEN
      RAISE EXCEPTION 'Purchase revision INSERT values changed; refusing an unsafe UoM patch';
    END IF;
    v_loop := replace(v_loop,v_insert_values,v_insert_values_with_uom);
  END IF;

  IF strpos(v_loop,v_uom_call)=0
     OR strpos(v_loop,v_insert_columns_with_uom)=0
     OR strpos(v_loop,v_insert_values_with_uom)=0 THEN
    RAISE EXCEPTION 'Purchase revision UoM resolver and persistence contract was not fully installed';
  END IF;

  v_patched := overlay(v_definition PLACING v_loop FROM v_start FOR (v_end-v_start+1));
  IF strpos(v_patched,'v_uom record;')=0 THEN
    IF strpos(v_patched,'v_line_item jsonb;')=0 THEN
      RAISE EXCEPTION 'Isolated purchase revision line variable declaration is missing';
    END IF;
    v_patched := replace(v_patched,'v_line_item jsonb;','v_line_item jsonb;'||E'\n  v_uom record;');
  END IF;

  EXECUTE v_patched;
END;
$patch$;

COMMIT;
