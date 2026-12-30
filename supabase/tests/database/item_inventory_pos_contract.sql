-- Read-only schema and trigger contract for the integrated item/inventory/POS flows.
DO $contract$
DECLARE v text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='branch_inventory_branch_product_warehouse_uidx') THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: branch inventory warehouse-granular unique index missing';
 END IF;
 IF EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.branch_inventory'::regclass AND conname='branch_inventory_branch_id_product_id_key') THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: legacy branch/product uniqueness still collapses warehouses';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND indexname='products_company_barcode_uidx') THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: company barcode uniqueness missing';
 END IF;
 IF NOT EXISTS(
   SELECT 1 FROM pg_policies
   WHERE schemaname='public' AND tablename='product_stock'
     AND cmd='SELECT' AND 'authenticated'::name=ANY(roles)
     AND qual LIKE '%user_profiles.company_id%'
 ) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: canonical product_stock company-scoped SELECT policy missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.pos_transaction_items'::regclass AND tgname='trg_pos_transaction_items_stock' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS sale stock trigger missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.pos_return_items'::regclass AND tgname='trg_pos_return_items_source_guard' AND NOT tgisinternal)
 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.pos_return_items'::regclass AND tgname='trg_pos_return_items_stock' AND NOT tgisinternal) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS return source guard or stock trigger missing';
 END IF;
 IF to_regprocedure('public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)') IS NULL
 OR to_regprocedure('public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)') IS NULL THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: atomic POS RPC missing';
 END IF;
 SELECT pg_get_functiondef('public.trg_pos_transaction_items_stock()'::regprocedure) INTO v;
 IF position('NEW.cost_per_unit' in v)=0 OR position('sale_out' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS sale stock movement does not use historical cost snapshot';
 END IF;
 SELECT pg_get_functiondef('public.sync_return_create_core_v1(uuid,jsonb,text)'::regprocedure) INTO v;
 IF position('عكس تكلفة المبيعات' in v)=0 OR position('تخفيض المخزون بسبب مرتجع مشتريات' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: return journals do not reverse inventory/COGS';
 END IF;
 IF position('v_return_cost_total' in v)=0 OR position('cost_per_unit_base' in v)=0
    OR position($q$code='1200'$q$ in v)=0 OR position($q$code='5000'$q$ in v)=0
    OR position($q$code='2145'$q$ in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: return accounting does not use historical base cost and inventory/COGS/input-tax accounts';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.movement_type_direction WHERE type='in' AND direction='in') THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: legacy inbound movement direction metadata missing';
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.pos_transaction_items i JOIN public.pos_transactions t ON t.id=i.transaction_id
   WHERE t.status='completed' AND NOT EXISTS(
     SELECT 1 FROM public.stock_movements m WHERE m.reference_type='pos_transaction' AND m.reference_line_id=i.id
   )
 ) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: completed POS item has no stock movement';
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.product_stock ps JOIN public.warehouses w ON w.id=ps.warehouse_id
   LEFT JOIN public.branch_inventory bi ON bi.branch_id=w.branch_id AND bi.product_id=ps.product_id AND bi.warehouse_id=ps.warehouse_id
   WHERE w.branch_id IS NOT NULL AND abs(coalesce(ps.quantity,0)-coalesce(bi.quantity,0))>0.000001
 ) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: branch warehouse cache differs from canonical product stock';
 END IF;
 IF EXISTS(
   SELECT 1 FROM public.product_stock ps LEFT JOIN public.item_warehouse_stock i USING(product_id,warehouse_id)
   WHERE abs(coalesce(ps.quantity,0)-coalesce(i.quantity,0))>0.000001
 ) THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: item warehouse cache differs from canonical product stock';
 END IF;
 IF to_regprocedure('public.get_product_warehouse_average_cost(uuid,uuid,uuid)') IS NULL THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: warehouse moving-average cost resolver missing';
 END IF;
 IF to_regprocedure('public.get_inventory_valuation(uuid,uuid,uuid)') IS NULL THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: reliable inventory valuation summary missing';
 END IF;
 IF to_regprocedure('public.create_product_with_opening_stocks_v1(jsonb,jsonb,jsonb,uuid)') IS NULL THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: atomic product/opening stock RPC missing';
 END IF;
 SELECT pg_get_functiondef('public.create_product_with_opening_stocks_v1(jsonb,jsonb,jsonb,uuid)'::regprocedure) INTO v;
 IF position('product_opening' in v)=0 OR position('stock_movements' in v)=0 OR position('product_batches' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: atomic product creation is missing opening movement or batch handling';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='purchase_items' AND column_name='cost_per_unit_base') THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: purchase historical base cost snapshot missing';
 END IF;
 SELECT pg_get_functiondef('public.sync_purchase_invoice_create_v1(uuid,jsonb)'::regprocedure) INTO v;
 IF position('v_cost_per_unit_base' in v)=0 OR position('v_item_discount_total' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: purchase line discount/cost allocation missing';
 END IF;
 SELECT pg_get_functiondef('public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure) INTO v;
 v:=regexp_replace(v,'[[:space:]]+','','g');
 IF position('v_base_total:=round(v_total/v_rate,2);' in v)=0
    OR position('v_base_inventory:=v_base_total-v_base_tax;' in v)=0
    OR position('v_base_inventory:=round(v_total/v_rate,2);' in v)>0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: purchase revision inventory debit is not computed after base total';
 END IF;
 SELECT pg_get_functiondef('public.sync_sales_invoice_create_v1(uuid,jsonb)'::regprocedure) INTO v;
 IF position('v_line_discount_total' in v)=0 OR position('v_taxable_ratio' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: sales line discount/tax allocation missing';
 END IF;
 -- Item allocation, warehouse cost and persisted base totals belong to the core RPC; the public wrapper only posts accounting.
 SELECT pg_get_functiondef('public.create_pos_transaction_full_v2_core(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)'::regprocedure) INTO v;
 IF position('line_tax_base' in v)=0 OR position('line_header_discount' in v)=0
    OR position('tax_ratio:=' in v)=0
    OR position('line_header_discount:=CASE' in v)=0
    OR position('tax:=(qty*price-discount-line_header_discount)*(item_tax_rate/100)' in v)=0
    OR position('line_total:=qty*price-discount-line_header_discount+tax' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS core does not allocate header discount and tax to each line';
 END IF;
 IF position('base_currency_subtotal' in v)=0 OR position('base_currency_total_amount' in v)=0
    OR position('base_currency_discount_amount' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS base-currency document totals are not persisted';
 END IF;
 IF position('cost:=public.get_product_warehouse_average_cost(p_company_id,product_id,p_warehouse_id)' in v)=0
    OR position('cost:=public.get_product_warehouse_average_cost(p_company_id,(item->>' in v)=0
    OR position('cost:=COALESCE(NULLIF(item->>' in v)>0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS COGS must use warehouse moving-average cost, not client cost';
 END IF;
 IF position('tax:=(qty*price-discount)*(item_tax_rate/100)' in v)=0
    OR position('item_tax_rate<0' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: POS tax must be initialized and validated from the line tax rate';
 END IF;
 SELECT pg_get_functiondef('public.get_inventory_valuation(uuid,uuid,uuid)'::regprocedure) INTO v;
 IF position('average_cost' in v)=0 OR position('positions' in v)=0
    OR position('warehouse_id' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: warehouse valuation must expose per-position moving-average costs';
 END IF;
 SELECT pg_get_functiondef('public.create_product_with_opening_stocks_v1(jsonb,jsonb,jsonb,uuid)'::regprocedure) INTO v;
 IF position('opening_period_id' in v)=0
    OR position('post_journal_entry_v3' in v)=0
    OR position('product-opening:' in v)=0
    OR position('1200' in v)=0
    OR position('3100' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: product opening stock must atomically post inventory against capital';
 END IF;
 SELECT pg_get_functiondef('public.check_expiring_products_and_notify()'::regprocedure) INTO v;
 IF position('product_batches' in v)=0
    OR position('user_profiles' in v)=0
    OR position('untracked_out.batch_id IS NULL' in v)=0
    OR position('FROM auth.users' in v)>0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: expiry alerts must be batch-aware and scoped to active users of the owning company';
 END IF;
 SELECT pg_get_functiondef('public.create_stock_adjustment_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric)'::regprocedure) INTO v;
 IF position('post_journal_entry_v3' in v)=0
    OR position('adjustment_in' in v)=0
    OR position('adjustment_out' in v)=0
    OR position('1200' in v)=0
    OR position('5000' in v)=0
    OR position('رصيد سالب تاريخياً' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: stock adjustments must be atomic, balanced, and must not mask negative balances';
 END IF;
 SELECT pg_get_functiondef('public.add_product_opening_stock_atomic_v1(uuid,uuid,uuid,numeric,numeric,uuid,uuid,uuid,text,date,date,text)'::regprocedure) INTO v;
 IF position('post_journal_entry_v3' in v)=0
    OR position('product_opening' in v)=0
    OR position('1200' in v)=0
    OR position('3100' in v)=0
    OR position('product-opening:' in v)=0
    OR position('v_was_existing' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: existing-product opening stock must atomically create the movement and capital-offset journal';
 END IF;
 SELECT pg_get_functiondef('public.assert_company_branch_write_access(uuid,uuid,uuid)'::regprocedure) INTO v;
 IF position('user_profiles' in v)=0 OR position('user_branches' in v)=0
    OR position('company_branches' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: inventory RPC access guard must validate company and branch write access';
 END IF;
 SELECT pg_get_functiondef('public.create_product_with_opening_stocks_v1(jsonb,jsonb,jsonb,uuid)'::regprocedure) INTO v;
 IF position('assert_company_branch_write_access' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: new-product opening stock RPC is missing company/branch authorization';
 END IF;
 SELECT pg_get_functiondef('public.create_stock_adjustment_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric)'::regprocedure) INTO v;
 IF position('assert_company_branch_write_access' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: stock adjustment RPC is missing company/branch authorization';
 END IF;
 SELECT pg_get_functiondef('public.add_product_opening_stock_atomic_v1(uuid,uuid,uuid,numeric,numeric,uuid,uuid,uuid,text,date,date,text)'::regprocedure) INTO v;
 IF position('assert_company_branch_write_access' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: existing-product opening stock RPC is missing company/branch authorization';
 END IF;
 SELECT pg_get_functiondef('public.apply_stock_adjustment_delta_atomic_v1(uuid,uuid,uuid,numeric,uuid,uuid,text,numeric)'::regprocedure) INTO v;
 IF position('create_stock_adjustment_atomic_v1' in v)=0
    OR position('pg_advisory_xact_lock' in v)=0
    OR position('FOR UPDATE' in v)=0 THEN
  RAISE EXCEPTION 'ITEM_CONTRACT_FAILED: manual stock deltas must serialize and post through the atomic adjustment RPC';
 END IF;
 RAISE NOTICE 'ITEM_INVENTORY_POS_CONTRACT: PASS';
END;
$contract$;