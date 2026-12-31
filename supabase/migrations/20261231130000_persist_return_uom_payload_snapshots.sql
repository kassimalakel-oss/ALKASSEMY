-- Reassert UoM snapshots on the final return RPC without replacing its later accounting logic.
BEGIN;

DO $patch_return_uom$
DECLARE
  v_definition text;
  v_patched text;
  v_snapshot_token text := 'v_uom.selected_unit_id';
  v_old_columns text := E'        discount_amount,tax_amount,total,reason,created_at\n      ) VALUES (';
  v_new_columns text := E'        discount_amount,tax_amount,total,reason,created_at,\n        selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base\n      ) VALUES (';
  v_old_values text := E'        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>''reason'',''''),now()\n      )';
  v_new_values text := E'        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>''reason'',''''),now(),\n        v_uom.selected_unit_id,v_uom.selected_unit_name,v_uom.selected_quantity,v_uom.unit_factor_to_base\n      )';
  v_loop_marker text := E'    IF p_return_kind=''sales'' THEN\n      INSERT INTO public.sales_return_items(';
  v_snapshot_count integer;
BEGIN
  SELECT pg_get_functiondef('public.sync_return_create_core_v1(uuid,jsonb,text)'::regprocedure)
    INTO v_definition;
  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Return create core RPC was not found';
  END IF;

  IF position('v_uom record;' IN v_definition)=0 THEN
    v_patched := replace(v_definition,'  v_item jsonb;',E'  v_item jsonb;\n  v_uom record;');
  ELSE
    v_patched := v_definition;
  END IF;
  IF position('v_uom record;' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not declare return UoM snapshot record';
  END IF;

  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    IF position(v_loop_marker IN v_patched)=0 THEN
      RAISE EXCEPTION 'Return item loop marker was not found; refusing unsafe UoM patch';
    END IF;
    v_patched := replace(v_patched,v_loop_marker,
      E'    SELECT * INTO v_uom\n    FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_item);\n\n' ||
      v_loop_marker);
  END IF;
  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not add validated UoM resolution to return item loop';
  END IF;

  v_snapshot_count :=
    (length(v_patched)-length(replace(v_patched,v_snapshot_token,''))) /
    length(v_snapshot_token);
  IF v_snapshot_count < 2 THEN
    IF position(v_old_columns IN v_patched)=0 OR position(v_old_values IN v_patched)=0 THEN
      RAISE EXCEPTION 'Return item insert layout changed; refusing unsafe UoM patch';
    END IF;
    v_patched := replace(v_patched,v_old_columns,v_new_columns);
    v_patched := replace(v_patched,v_old_values,v_new_values);
  END IF;

  v_snapshot_count :=
    (length(v_patched)-length(replace(v_patched,v_snapshot_token,''))) /
    length(v_snapshot_token);
  IF v_snapshot_count < 2
     OR position('selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Return RPC does not persist UoM snapshots for both sales and purchase return lines';
  END IF;

  EXECUTE v_patched;
END;
$patch_return_uom$;

COMMIT;
