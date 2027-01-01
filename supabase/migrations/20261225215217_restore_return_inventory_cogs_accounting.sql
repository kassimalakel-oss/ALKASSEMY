-- Restore perpetual-inventory accounting for general (non-POS) returns.
-- This patches the existing atomic RPC in-place while preserving its validation,
-- idempotency, source-line guards, batch allocation triggers and party posting.
DO $migration$
DECLARE
  v_definition text;
  v_anchor text;
  v_replacement text;
BEGIN
  SELECT pg_get_functiondef('public.sync_return_create_core_v1(uuid,jsonb,text)'::regprocedure)
    INTO v_definition;

  IF position('v_inventory_cost numeric := 0;' IN v_definition) > 0
     OR position('عكس تكلفة المبيعات' IN v_definition) > 0
     OR position('تخفيض المخزون بسبب مرتجع مشتريات' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'Return inventory/COGS accounting patch is already present; refusing duplicate patch';
  END IF;

  v_anchor := '  v_party_type text;';
  v_replacement := v_anchor || E'\n  v_inventory_cost numeric := 0;\n  v_inventory_account_id uuid;\n  v_cogs_account_id uuid;';
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Return RPC declaration anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  v_anchor := E'    END IF;\n\n    IF v_product_id IS NOT NULL THEN';
  v_replacement := E'    END IF;\n\n    -- Cost is captured by the source-line guard in base currency.\n    IF v_product_id IS NOT NULL THEN\n      IF v_cost IS NULL OR v_cost < 0 THEN\n        RAISE EXCEPTION USING ERRCODE=\'23514\', MESSAGE=\'التكلفة التاريخية لسطر المرتجع غير صالحة\';\n      END IF;\n      v_inventory_cost := round(v_inventory_cost + (v_quantity * v_cost), 2);\n    END IF;\n\n    IF v_product_id IS NOT NULL THEN';
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Return line cost accumulation anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  v_anchor := E'  IF v_return_account_id IS NULL THEN\n    RAISE EXCEPTION USING ERRCODE=\'P0001\', MESSAGE=\'حساب مردودات المبيعات/المشتريات غير مهيأ\';\n  END IF;';
  v_replacement := v_anchor || E'\n\n  -- Perpetual-inventory accounts are mandatory whenever returned stock has a cost.\n  IF v_inventory_cost > 0 THEN\n    SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts\n    WHERE company_id=v_company_id AND code=\'1200\'\n      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;\n    IF v_inventory_account_id IS NULL THEN\n      RAISE EXCEPTION USING ERRCODE=\'P0001\', MESSAGE=\'حساب المخزون 1200 غير مهيأ لمعالجة تكلفة المرتجع\';\n    END IF;\n    IF p_return_kind=\'sales\' THEN\n      SELECT id INTO v_cogs_account_id FROM public.chart_of_accounts\n      WHERE company_id=v_company_id AND code=\'5000\'\n        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;\n      IF v_cogs_account_id IS NULL THEN\n        RAISE EXCEPTION USING ERRCODE=\'P0001\', MESSAGE=\'حساب تكلفة المبيعات 5000 غير مهيأ\';\n      END IF;\n    END IF;\n  END IF;';
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Return inventory account anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  v_anchor := E'    v_details := v_details || jsonb_build_array(jsonb_build_object(\n      \'account_id\',v_party_account_id,\'debit\',0,\'credit\',v_credit_base,';
  v_replacement := E'    IF v_inventory_cost > 0 THEN\n      -- Reverse the original COGS at the exact historical base-currency cost.\n      v_details := v_details || jsonb_build_array(\n        jsonb_build_object(\n          \'account_id\',v_inventory_account_id,\'debit\',v_inventory_cost,\'credit\',0,\n          \'description\',\'إعادة المخزون وعكس تكلفة المبيعات - \'||v_return_number),\n        jsonb_build_object(\n          \'account_id\',v_cogs_account_id,\'debit\',0,\'credit\',v_inventory_cost,\n          \'description\',\'عكس تكلفة المبيعات - \'||v_return_number));\n    END IF;\n\n' || v_anchor;
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Sales return COGS journal insertion anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  v_anchor := E'  ELSE\n    v_details := jsonb_build_array(jsonb_build_object(\n      \'account_id\',v_party_account_id,\'debit\',v_total_base,\'credit\',0,';
  v_replacement := E'  ELSE\n    -- A purchase return reverses the supplier liability and the historical\n    -- inventory asset (plus recoverable input VAT), not a purchases-only contra line.\n    IF v_inventory_cost > (v_total_base-v_tax_base) + 0.05 THEN
      RAISE EXCEPTION USING ERRCODE=\'23514\',
        MESSAGE=\'تكلفة مخزون مرتجع المشتريات تتجاوز صافي قيمة المورد؛ يلزم تسوية المصدر\';
    END IF;
    v_details := jsonb_build_array(jsonb_build_object(\n      \'account_id\',v_party_account_id,\'debit\',v_total_base,\'credit\',0,';
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Purchase return journal replacement anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  v_anchor := E'      \'account_id\',v_return_account_id,\'debit\',0,\'credit\',v_total_base,\n      \'description\',\'مردودات مشتريات - \'||v_return_number));';
  v_replacement := E'      \'account_id\',v_inventory_account_id,\'debit\',0,\'credit\',v_inventory_cost,\n      \'description\',\'تخفيض المخزون بسبب مرتجع مشتريات - \'||v_return_number));\n    IF (v_total_base-v_tax_base-v_inventory_cost) > 0.005 THEN
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        \'account_id\',v_return_account_id,\'debit\',0,\'credit\',round(v_total_base-v_tax_base-v_inventory_cost,2),
        \'description\',\'تسوية الجزء غير المخزني من مرتجع المشتريات - \'||v_return_number));
    END IF;
    IF v_tax_base > 0 THEN\n      SELECT id INTO v_tax_account_id FROM public.chart_of_accounts\n      WHERE company_id=v_company_id AND code=\'2145\'\n        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;\n      IF v_tax_account_id IS NULL THEN\n        RAISE EXCEPTION USING ERRCODE=\'P0001\', MESSAGE=\'حساب ضريبة المدخلات 2145 غير مهيأ\';\n      END IF;\n      v_details := v_details || jsonb_build_array(jsonb_build_object(\n        \'account_id\',v_tax_account_id,\'debit\',0,\'credit\',v_tax_base,\n        \'description\',\'عكس ضريبة المدخلات لمرتجع المشتريات - \'||v_return_number));\n    END IF;';
  IF position(v_anchor IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Purchase return inventory/tax journal anchor not found';
  END IF;
  v_definition := replace(v_definition, v_anchor, v_replacement);

  EXECUTE v_definition;
END;
$migration$;
