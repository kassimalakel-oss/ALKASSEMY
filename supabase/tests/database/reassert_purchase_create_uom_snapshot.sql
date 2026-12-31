-- Reassert purchase-create UoM snapshot validation after the legacy offline-purchase
-- and purchase-cost migrations rewrite sync_purchase_invoice_create_v1.
-- This is isolated-test setup only; the deployed function already contains this behavior.
BEGIN;

DO $patch_purchase_create_uom$
DECLARE
  v_definition text;
  v_patched text;
  v_insert_marker text := '    INSERT INTO public.purchase_items (';
  v_old_columns text := E'      created_at, expiry_date, cost_per_unit_base\n    ) VALUES (';
  v_new_columns text := E'      created_at, expiry_date, cost_per_unit_base,\n      selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base\n    ) VALUES (';
  v_old_values text := E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base\n    )';
  v_new_values text := E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base,\n      v_uom.selected_unit_id, v_uom.selected_unit_name,\n      v_uom.selected_quantity, v_uom.unit_factor_to_base\n    )';
  v_old_columns_external text := E'      created_at, expiry_date, cost_per_unit_base, integration_external_line_id\n    ) VALUES (';
  v_new_columns_external text := E'      created_at, expiry_date, cost_per_unit_base, integration_external_line_id,\n      selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base\n    ) VALUES (';
  v_old_values_external text := E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base,\n      NULLIF(v_item->>''external_line_id'', '''')\n    )';
  v_new_values_external text := E'      NULLIF(v_item->>''expiry_date'', '''')::date, v_cost_per_unit_base,\n      NULLIF(v_item->>''external_line_id'', ''''),\n      v_uom.selected_unit_id, v_uom.selected_unit_name,\n      v_uom.selected_quantity, v_uom.unit_factor_to_base\n    )';
BEGIN
  SELECT pg_get_functiondef('public.sync_purchase_invoice_create_v1(uuid,jsonb)'::regprocedure)
    INTO v_definition;
  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Purchase invoice create RPC was not found';
  END IF;

  IF position('v_uom record;' IN v_definition)=0 THEN
    v_patched := replace(v_definition,'  v_item jsonb;',E'  v_item jsonb;\n  v_uom record;');
  ELSE
    v_patched := v_definition;
  END IF;
  IF position('v_uom record;' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not declare purchase invoice UoM snapshot record';
  END IF;

  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    IF position(v_insert_marker IN v_patched)=0 THEN
      RAISE EXCEPTION 'Purchase item INSERT marker was not found';
    END IF;
    v_patched := replace(v_patched,v_insert_marker,
      E'    SELECT * INTO v_uom\n    FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_item);\n\n' ||
      v_insert_marker);
  END IF;
  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not add validated UoM resolution to purchase line loop';
  END IF;

  IF position('v_uom.selected_unit_id, v_uom.selected_unit_name' IN v_patched)=0
     OR position('v_uom.selected_quantity, v_uom.unit_factor_to_base' IN v_patched)=0 THEN
    IF position(v_old_columns_external IN v_patched)>0
       AND position(v_old_values_external IN v_patched)>0 THEN
      v_patched := replace(v_patched,v_old_columns_external,v_new_columns_external);
      v_patched := replace(v_patched,v_old_values_external,v_new_values_external);
    ELSIF position(v_old_columns IN v_patched)>0
       AND position(v_old_values IN v_patched)>0 THEN
      v_patched := replace(v_patched,v_old_columns,v_new_columns);
      v_patched := replace(v_patched,v_old_values,v_new_values);
    ELSE
      RAISE EXCEPTION 'Purchase item insert layout changed; refusing unsafe UoM patch';
    END IF;
  END IF;

  IF position('selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base' IN v_patched)=0
     OR position('v_uom.selected_unit_id, v_uom.selected_unit_name' IN v_patched)=0
     OR position('v_uom.selected_quantity, v_uom.unit_factor_to_base' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Purchase invoice create RPC does not persist all validated UoM snapshot fields';
  END IF;

  EXECUTE v_patched;
END;
$patch_purchase_create_uom$;

COMMIT;
