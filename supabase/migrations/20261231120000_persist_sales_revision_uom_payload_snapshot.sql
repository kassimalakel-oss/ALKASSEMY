-- Persist validated UoM snapshots when an atomic sales invoice revision reposts its replacement lines.
-- Reassert after later migrations that rewrite the sales create RPC, preserving either supported line schema.
BEGIN;

DO $patch_sales_create_uom$
DECLARE
  v_definition text;
  v_patched text;
  v_old_columns text := E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code\n    ) VALUES (';
  v_new_columns text := E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code,\n      selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base\n    ) VALUES (';
  v_old_values text := E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency\n    )';
  v_new_values text := E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency,\n      v_uom.selected_unit_id, v_uom.selected_unit_name,\n      v_uom.selected_quantity, v_uom.unit_factor_to_base\n    )';
  v_old_columns_external text := E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code, integration_external_line_id\n    ) VALUES (';
  v_new_columns_external text := E'      created_at, expiry_date, cost_per_unit_base, cost_currency_code, integration_external_line_id,\n      selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base\n    ) VALUES (';
  v_old_values_external text := E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency, NULLIF(v_item->>''external_line_id'', '''')\n    )';
  v_new_values_external text := E'      now(), NULLIF(v_item->>''expiry_date'', '''')::date,\n      v_cost, v_cost_currency, NULLIF(v_item->>''external_line_id'', ''''),\n      v_uom.selected_unit_id, v_uom.selected_unit_name,\n      v_uom.selected_quantity, v_uom.unit_factor_to_base\n    )';
  v_insert_marker text := '    INSERT INTO public.sales_invoice_items (';
BEGIN
  SELECT pg_get_functiondef('public.sync_sales_invoice_create_v1(uuid,jsonb)'::regprocedure)
    INTO v_definition;
  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Sales invoice create RPC was not found';
  END IF;

  IF position('v_uom record;' IN v_definition)=0 THEN
    v_patched := replace(v_definition,'  v_item jsonb;',E'  v_item jsonb;\n  v_uom record;');
  ELSE
    v_patched := v_definition;
  END IF;
  IF position('v_uom record;' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not declare sales invoice UoM snapshot record';
  END IF;

  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    IF position(v_insert_marker IN v_patched)=0 THEN
      RAISE EXCEPTION 'Sales invoice item INSERT marker was not found';
    END IF;
    v_patched := replace(v_patched,v_insert_marker,
      E'    SELECT * INTO v_uom\n    FROM public.resolve_product_uom_snapshot(v_company_id,v_product_id,v_quantity,v_item);\n\n' ||
      v_insert_marker);
  END IF;
  IF position('public.resolve_product_uom_snapshot(' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Could not add validated UoM resolution to sales invoice line loop';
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
      RAISE EXCEPTION 'Sales invoice line insert layout changed; refusing unsafe UoM patch';
    END IF;
  END IF;

  IF position('selected_unit_id, selected_unit_name, selected_quantity, unit_factor_to_base' IN v_patched)=0
     OR position('v_uom.selected_unit_id, v_uom.selected_unit_name' IN v_patched)=0
     OR position('v_uom.selected_quantity, v_uom.unit_factor_to_base' IN v_patched)=0 THEN
    RAISE EXCEPTION 'Sales invoice line insert does not persist all validated UoM snapshot fields';
  END IF;

  EXECUTE v_patched;
END;
$patch_sales_create_uom$;

COMMIT;
