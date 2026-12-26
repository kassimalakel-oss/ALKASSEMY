
-- Warehouse-level cache identity and reconstruction from product_stock.
ALTER TABLE public.branch_inventory DROP CONSTRAINT IF EXISTS branch_inventory_branch_id_product_id_key;
CREATE UNIQUE INDEX IF NOT EXISTS branch_inventory_branch_product_warehouse_uidx
 ON public.branch_inventory(branch_id,product_id,warehouse_id) NULLS NOT DISTINCT;
DELETE FROM public.branch_inventory;
INSERT INTO public.branch_inventory(branch_id,product_id,warehouse_id,quantity,last_updated,created_at)
SELECT w.branch_id,ps.product_id,ps.warehouse_id,COALESCE(ps.quantity,0),now(),now()
FROM public.product_stock ps JOIN public.warehouses w ON w.id=ps.warehouse_id
WHERE w.branch_id IS NOT NULL
ON CONFLICT(branch_id,product_id,warehouse_id) DO UPDATE
SET quantity=EXCLUDED.quantity,last_updated=now();

CREATE UNIQUE INDEX IF NOT EXISTS products_company_barcode_uidx
 ON public.products(company_id,lower(btrim(barcode)))
 WHERE barcode IS NOT NULL AND btrim(barcode)<>'';

ALTER TABLE public.pos_transactions DROP CONSTRAINT IF EXISTS pos_transactions_payment_method_check;
ALTER TABLE public.pos_transactions ADD CONSTRAINT pos_transactions_payment_method_check
 CHECK(payment_method=ANY(ARRAY['cash','bank','card','transfer','wallet']));
ALTER TABLE public.pos_transactions ADD COLUMN IF NOT EXISTS request_hash text;
ALTER TABLE public.pos_returns ADD COLUMN IF NOT EXISTS currency_code text NOT NULL DEFAULT 'YER';
ALTER TABLE public.pos_returns ADD COLUMN IF NOT EXISTS request_hash text;
ALTER TABLE public.pos_return_items ADD COLUMN IF NOT EXISTS source_item_id uuid;
ALTER TABLE public.pos_return_items ADD COLUMN IF NOT EXISTS cost_per_unit_base numeric;
DO $$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='pos_return_items_source_item_id_fkey') THEN
  ALTER TABLE public.pos_return_items ADD CONSTRAINT pos_return_items_source_item_id_fkey
   FOREIGN KEY(source_item_id) REFERENCES public.pos_transaction_items(id) ON DELETE RESTRICT;
 END IF;
END $$;

CREATE OR REPLACE FUNCTION public.trg_stock_movement_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_dir text;
  v_delta numeric;
  v_new_bal numeric;
  v_branch uuid;
  v_current_balance numeric;
BEGIN
  SELECT direction INTO v_dir
  FROM public.movement_type_direction
  WHERE type = NEW.type;

  IF v_dir IS NULL THEN
    RAISE EXCEPTION 'نوع حركة غير معروف: % — أضفه إلى movement_type_direction', NEW.type;
  END IF;

  IF NEW.quantity IS NULL OR NEW.quantity <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'يجب أن تكون كمية حركة المخزون أكبر من صفر';
  END IF;

  IF NEW.branch_id IS NULL THEN
    SELECT branch_id INTO v_branch
    FROM public.warehouses
    WHERE id = NEW.warehouse_id;
    NEW.branch_id := v_branch;
  END IF;

  v_delta := CASE WHEN v_dir = 'in' THEN NEW.quantity ELSE -NEW.quantity END;
  PERFORM set_config('app.stock_engine', 'engine', true);

  -- Create a zero row if this product has never moved in this warehouse.
  INSERT INTO public.product_stock
    (company_id, product_id, warehouse_id, quantity, updated_at)
  VALUES
    (NEW.company_id, NEW.product_id, NEW.warehouse_id, 0, now())
  ON CONFLICT (company_id, product_id, warehouse_id) DO NOTHING;

  -- The row lock serializes concurrent sales of the same product/warehouse.
  SELECT COALESCE(quantity, 0) INTO v_current_balance
  FROM public.product_stock
  WHERE company_id = NEW.company_id
    AND product_id = NEW.product_id
    AND warehouse_id = NEW.warehouse_id
  FOR UPDATE;

  IF v_dir = 'out' AND v_current_balance < NEW.quantity THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = format(
        'INSUFFICIENT_STOCK: المنتج %s في المستودع %s، المتاح %s والمطلوب %s',
        NEW.product_id, NEW.warehouse_id, v_current_balance, NEW.quantity
      );
  END IF;

  UPDATE public.product_stock
  SET quantity = v_current_balance + v_delta,
      updated_at = now()
  WHERE company_id = NEW.company_id
    AND product_id = NEW.product_id
    AND warehouse_id = NEW.warehouse_id;

  INSERT INTO public.item_warehouse_stock
    (product_id, warehouse_id, quantity, updated_at)
  VALUES
    (NEW.product_id, NEW.warehouse_id, v_delta, now())
  ON CONFLICT (product_id, warehouse_id)
  DO UPDATE SET quantity = item_warehouse_stock.quantity + v_delta,
                updated_at = now()
  RETURNING quantity INTO v_new_bal;

  NEW.before_quantity := v_new_bal - v_delta;
  NEW.after_quantity := v_new_bal;

  UPDATE public.products
  SET quantity = COALESCE(quantity, 0) + v_delta
  WHERE id = NEW.product_id
    AND company_id = NEW.company_id;

  IF NEW.branch_id IS NOT NULL THEN
    INSERT INTO public.branch_inventory
      (branch_id, product_id, warehouse_id, quantity, last_updated)
    VALUES
      (NEW.branch_id, NEW.product_id, NEW.warehouse_id, v_delta, now())
    ON CONFLICT (branch_id, product_id, warehouse_id)
    DO UPDATE SET quantity = branch_inventory.quantity + v_delta,
                  last_updated = now();
  END IF;

  RETURN NEW;
END;
$function$;
CREATE OR REPLACE FUNCTION public.rebuild_stock_caches()
 RETURNS void
 LANGUAGE plpgsql
AS $function$ DECLARE rec record; v_dir text; v_delta numeric;
BEGIN
  PERFORM set_config('app.stock_engine', 'engine', true);

  TRUNCATE item_warehouse_stock;
  UPDATE product_stock SET quantity = 0;
  UPDATE products SET quantity = 0;
  TRUNCATE public.branch_inventory;

  FOR rec IN SELECT * FROM stock_movements ORDER BY created_at, id LOOP
    SELECT direction INTO v_dir FROM movement_type_direction WHERE type = rec.type;
    IF v_dir IS NULL THEN CONTINUE; END IF;
    v_delta := CASE WHEN v_dir = 'in' THEN rec.quantity ELSE -rec.quantity END;

    INSERT INTO product_stock (company_id, product_id, warehouse_id, quantity, updated_at)
    VALUES (rec.company_id, rec.product_id, rec.warehouse_id, v_delta, now())
    ON CONFLICT (company_id, product_id, warehouse_id)
    DO UPDATE SET quantity = product_stock.quantity + v_delta, updated_at = now();

    INSERT INTO item_warehouse_stock (product_id, warehouse_id, quantity, updated_at)
    VALUES (rec.product_id, rec.warehouse_id, v_delta, now())
    ON CONFLICT (product_id, warehouse_id)
    DO UPDATE SET quantity = item_warehouse_stock.quantity + v_delta, updated_at = now();

    UPDATE products SET quantity = quantity + v_delta WHERE id = rec.product_id;

    IF rec.branch_id IS NOT NULL THEN
      INSERT INTO branch_inventory (branch_id, product_id, warehouse_id, quantity, last_updated)
      VALUES (rec.branch_id, rec.product_id, rec.warehouse_id, v_delta, now())
      ON CONFLICT (branch_id, product_id, warehouse_id)
      DO UPDATE SET quantity = branch_inventory.quantity + v_delta, last_updated = now();
    END IF;
  END LOOP;

  WITH signed AS (
    SELECT mv.id, mv.product_id, mv.warehouse_id, mv.created_at,
           mv.quantity * CASE WHEN d.direction = 'in' THEN 1 ELSE -1 END AS movement_delta
    FROM stock_movements mv
    JOIN movement_type_direction d ON d.type = mv.type
  ),
  running AS (
    SELECT id, movement_delta,
           COALESCE(SUM(movement_delta) OVER (
               PARTITION BY product_id, warehouse_id
               ORDER BY created_at, id
               ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0) AS before_qty
    FROM signed
  )
  UPDATE stock_movements tgt
  SET before_quantity = run.before_qty,
      after_quantity  = run.before_qty + run.movement_delta
  FROM running run
  WHERE tgt.id = run.id;
END; $function$;
CREATE OR REPLACE FUNCTION public.trg_pos_transaction_items_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_company uuid; v_branch uuid; v_wh uuid; v_period uuid; v_actor uuid; v_status text;
BEGIN
 SELECT t.company_id,t.branch_id,t.warehouse_id,t.period_id,COALESCE(t.user_id,t.created_by),t.status
 INTO v_company,v_branch,v_wh,v_period,v_actor,v_status
 FROM public.pos_transactions t WHERE t.id=NEW.transaction_id FOR UPDATE;
 IF v_wh IS NULL OR v_company IS NULL OR v_status IS DISTINCT FROM 'completed' THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='عملية نقاط البيع بلا شركة/مخزن أو ليست مكتملة';
 END IF;
 IF NEW.quantity IS NULL OR NEW.quantity<=0 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='كمية صنف نقاط البيع يجب أن تكون أكبر من صفر'; END IF;
 INSERT INTO public.stock_movements(company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,reference_type,reference_id,
 reference_line_id,movement_number,notes,created_by,period_id,created_at)
 VALUES(v_company,NEW.product_id,v_wh,v_branch,'sale_out',NEW.quantity,COALESCE(NEW.cost_per_unit,0),'pos_transaction',
 NEW.transaction_id,NEW.id,'MV-POS-'||replace(NEW.id::text,'-',''),'حركة صرف مخزون تلقائية لمعاملة نقاط البيع',
 v_actor,v_period,COALESCE(NEW.created_at,now()));
 RETURN NULL;
END; $function$;
DROP TRIGGER IF EXISTS trg_pos_transaction_items_stock ON public.pos_transaction_items;
CREATE TRIGGER trg_pos_transaction_items_stock AFTER INSERT ON public.pos_transaction_items
FOR EACH ROW EXECUTE FUNCTION public.trg_pos_transaction_items_stock();

CREATE OR REPLACE FUNCTION public.guard_pos_return_source_item()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_original uuid; v_company uuid; v_product uuid; v_sold_qty numeric; v_sold_cost numeric; v_sold_txn uuid; v_returned numeric;
BEGIN
 SELECT r.original_transaction_id,r.company_id INTO v_original,v_company FROM public.pos_returns r WHERE r.id=NEW.return_id FOR UPDATE;
 IF v_original IS NULL OR NEW.source_item_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='يجب ربط مرتجع نقاط البيع بسطر البيع الأصلي'; END IF;
 SELECT i.product_id,i.quantity,i.cost_per_unit,i.transaction_id INTO v_product,v_sold_qty,v_sold_cost,v_sold_txn
 FROM public.pos_transaction_items i WHERE i.id=NEW.source_item_id FOR UPDATE;
 IF v_sold_txn IS DISTINCT FROM v_original OR v_product IS DISTINCT FROM NEW.product_id
 OR NOT EXISTS(SELECT 1 FROM public.pos_transactions t WHERE t.id=v_original AND t.company_id=v_company AND t.status='completed') THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='سطر مصدر مرتجع نقاط البيع لا يطابق الصنف أو الفاتورة الأصلية';
 END IF;
 SELECT COALESCE(sum(ri.quantity),0) INTO v_returned FROM public.pos_return_items ri JOIN public.pos_returns r ON r.id=ri.return_id
 WHERE ri.source_item_id=NEW.source_item_id AND r.id<>NEW.return_id AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
 IF NEW.quantity IS NULL OR NEW.quantity<=0 OR v_returned+NEW.quantity>COALESCE(v_sold_qty,0)+0.000001 THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='كمية مرتجع نقاط البيع تتجاوز الكمية المباعة المتبقية';
 END IF;
 NEW.cost_per_unit:=COALESCE(v_sold_cost,0); NEW.cost_per_unit_base:=COALESCE(v_sold_cost,0); RETURN NEW;
END; $function$;
CREATE OR REPLACE FUNCTION public.trg_pos_return_items_stock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_company uuid; v_branch uuid; v_wh uuid; v_period uuid; v_actor uuid; v_number text;
BEGIN
 SELECT r.company_id,r.branch_id,r.warehouse_id,r.period_id,COALESCE(r.user_id,r.created_by),r.return_number INTO v_company,v_branch,v_wh,v_period,v_actor,v_number
 FROM public.pos_returns r WHERE r.id=NEW.return_id;
 IF v_wh IS NULL THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='مرتجع نقاط البيع بلا مخزن إرجاع'; END IF;
 INSERT INTO public.stock_movements(company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,reference_type,reference_id,
 reference_line_id,movement_number,notes,created_by,period_id,created_at)
 VALUES(v_company,NEW.product_id,v_wh,v_branch,'return_in',NEW.quantity,COALESCE(NEW.cost_per_unit_base,NEW.cost_per_unit,0),
 'pos_return',NEW.return_id,NEW.id,'MV-POS-RET-'||replace(NEW.id::text,'-',''),'إرجاع مخزون مرتجع نقاط البيع '||COALESCE(v_number,''),
 v_actor,v_period,COALESCE(NEW.created_at,now()));
 RETURN NULL;
END; $function$;
DROP TRIGGER IF EXISTS trg_pos_return_items_source_guard ON public.pos_return_items;
CREATE TRIGGER trg_pos_return_items_source_guard BEFORE INSERT ON public.pos_return_items
FOR EACH ROW EXECUTE FUNCTION public.guard_pos_return_source_item();
DROP TRIGGER IF EXISTS trg_pos_return_items_stock ON public.pos_return_items;
CREATE TRIGGER trg_pos_return_items_stock AFTER INSERT ON public.pos_return_items
FOR EACH ROW EXECUTE FUNCTION public.trg_pos_return_items_stock();

REVOKE ALL ON FUNCTION public.guard_pos_return_source_item() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.trg_pos_return_items_stock() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.trg_pos_transaction_items_stock() FROM PUBLIC,anon,authenticated;
CREATE OR REPLACE FUNCTION public.sync_return_create_core_v1(p_operation_id uuid, p_payload jsonb, p_return_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_profile record;
  v_header jsonb;
  v_item jsonb;
  v_company_id uuid;
  v_branch_id uuid;
  v_warehouse_id uuid;
  v_party_id uuid;
  v_source_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_date date;
  v_currency text;
  v_base_currency text;
  v_rate numeric;
  v_subtotal numeric := 0;
  v_discount numeric := 0;
  v_tax numeric := 0;
  v_bonus numeric := 0;
  v_total numeric := 0;
  v_return_id uuid;
  v_return_number text;
  v_line_id uuid;
  v_product_id uuid;
  v_source_item_id uuid;
  v_quantity numeric;
  v_unit_price numeric;
  v_line_discount numeric;
  v_line_tax numeric;
  v_line_total numeric;
  v_cost numeric;
  v_return_cost_total numeric := 0;
  v_inventory_account_id uuid;
  v_cogs_account_id uuid;
  v_vat_input_account_id uuid;
  v_purchase_variance numeric := 0;
  v_account_id uuid;
  v_return_account_id uuid;
  v_tax_account_id uuid;
  v_party_account_id uuid;
  v_cash_account_id uuid;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_payload_hash text;
  v_existing record;
  v_result jsonb;
  v_details jsonb := '[]'::jsonb;
  v_net_base numeric;
  v_tax_base numeric;
  v_total_base numeric;
  v_credit_base numeric;
  v_party_type text;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لمزامنة المرتجع';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR jsonb_typeof(p_payload->'header') <> 'object'
     OR jsonb_typeof(p_payload->'items') <> 'array'
     OR jsonb_array_length(p_payload->'items') = 0
     OR p_return_kind IS NULL OR p_return_kind NOT IN ('sales','purchase') THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات المرتجع أو تفاصيله غير صالحة';
  END IF;

  v_header := p_payload->'header';
  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('return-create:' || p_return_kind || ':' || p_operation_id::text, 0)
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type <> (p_return_kind || '_return.create')
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: معرّف العملية مستخدم مسبقاً ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='العملية قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  v_company_id := NULLIF(v_header->>'company_id','')::uuid;
  v_branch_id := NULLIF(v_header->>'branch_id','')::uuid;
  v_warehouse_id := NULLIF(v_header->>'warehouse_id','')::uuid;
  v_party_id := NULLIF(v_header->>'party_id','')::uuid;
  v_source_id := CASE WHEN p_return_kind='sales'
    THEN NULLIF(v_header->>'original_invoice_id','')::uuid
    ELSE NULLIF(v_header->>'purchase_id','')::uuid END;
  v_period_id := NULLIF(v_header->>'period_id','')::uuid;
  v_cash_box_id := NULLIF(v_header->>'cash_box_id','')::uuid;
  v_date := COALESCE(NULLIF(v_header->>'return_date','')::date, current_date);
  v_currency := COALESCE(NULLIF(v_header->>'currency',''),'YER');
  v_rate := COALESCE(NULLIF(v_header->>'exchange_rate','')::numeric,1);
  v_bonus := COALESCE(NULLIF(v_header->>'bonus_amount','')::numeric,0);

  IF v_company_id IS NULL OR v_branch_id IS NULL OR v_warehouse_id IS NULL
     OR v_party_id IS NULL OR v_source_id IS NULL OR v_rate <= 0 OR v_bonus < 0
     OR NULLIF(v_header->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='حقول المرتجع أو هوية منشئه غير صالحة';
  END IF;

  SELECT up.company_id, up.role, up.user_type, up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول للعمل على هذه الشركة';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id=v_branch_id AND b.company_id=v_company_id AND COALESCE(b.is_active,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إنشاء مرتجع في هذا الفرع';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.warehouses w
    WHERE w.id=v_warehouse_id AND w.company_id=v_company_id
      AND (w.branch_id IS NULL OR w.branch_id=v_branch_id) AND COALESCE(w.is_active,true)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='المستودع غير صالح لهذا الفرع';
  END IF;

  IF p_return_kind='sales' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.sales_invoices i
      WHERE i.id=v_source_id AND i.company_id=v_company_id
        AND i.party_id=v_party_id AND i.warehouse_id=v_warehouse_id
        AND i.status IN ('confirmed','completed','posted')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='فاتورة البيع الأصلية غير صالحة أو لا تطابق العميل والمستودع';
    END IF;
    v_party_type := 'customer';
  ELSE
    IF NOT EXISTS (
      SELECT 1 FROM public.purchases p
      WHERE p.id=v_source_id AND p.company_id=v_company_id
        AND p.party_id=v_party_id AND p.warehouse_id=v_warehouse_id
        AND p.status IN ('confirmed','completed','posted')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='فاتورة الشراء الأصلية غير صالحة أو لا تطابق المورد والمستودع';
    END IF;
    v_party_type := 'supplier';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.parties p
    WHERE p.id=v_party_id AND p.company_id=v_company_id AND COALESCE(p.is_active,false)
      AND (p.party_type=v_party_type OR v_party_type=ANY(COALESCE(p.roles,ARRAY[]::text[])))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الطرف المحدد غير صالح لنوع المرتجع';
  END IF;

  IF v_period_id IS NULL THEN
    SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
    WHERE fp.company_id=v_company_id AND COALESCE(fp.is_active,false)
      AND NOT COALESCE(fp.is_closed,false) AND v_date BETWEEN fp.start_date AND fp.end_date
    ORDER BY fp.period_number DESC LIMIT 1;
  END IF;
  IF v_period_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=v_period_id AND fp.company_id=v_company_id
      AND COALESCE(fp.is_active,false) AND NOT COALESCE(fp.is_closed,false)
      AND v_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='FISCAL_PERIOD_CLOSED: الفترة المالية مغلقة أو لا تشمل تاريخ المرتجع';
  END IF;
  IF v_cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_cash_box_id AND cb.company_id=v_company_id
      AND (cb.branch_id IS NULL OR cb.branch_id=v_branch_id)
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الصندوق المحدد غير صالح';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_company_id LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');
  IF v_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='سعر صرف العملة الأساسية يجب أن يساوي واحداً';
  END IF;

  -- Lock source lines in a deterministic order before calculating totals.
  FOR v_item IN
    SELECT value FROM jsonb_array_elements(p_payload->'items') ORDER BY value->>'source_item_id'
  LOOP
    v_quantity := COALESCE(NULLIF(v_item->>'quantity','')::numeric,0);
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price','')::numeric,0);
    v_line_discount := COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    v_line_tax := COALESCE(NULLIF(v_item->>'tax_amount','')::numeric,0);
    v_line_total := COALESCE(NULLIF(v_item->>'total','')::numeric, v_quantity*v_unit_price-v_line_discount+v_line_tax);
    IF v_quantity<=0 OR v_unit_price<0 OR v_line_discount<0 OR v_line_tax<0
       OR v_line_discount>v_quantity*v_unit_price
       OR abs(v_line_total-(v_quantity*v_unit_price-v_line_discount+v_line_tax))>0.02 THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='كمية أو سعر أو خصم أو ضريبة أحد أسطر المرتجع غير صالحة';
    END IF;
    v_product_id := NULLIF(v_item->>'product_id','')::uuid;
    v_source_item_id := NULLIF(v_item->>'source_item_id','')::uuid;
    IF v_product_id IS NOT NULL AND v_source_item_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='يجب ربط صنف المرتجع بسطر المستند الأصلي';
    END IF;
    v_subtotal := v_subtotal + v_quantity*v_unit_price;
    v_discount := v_discount + v_line_discount;
    v_tax := v_tax + v_line_tax;
  END LOOP;
  v_total := v_subtotal-v_discount+v_tax;
  IF v_total<=0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='إجمالي المرتجع يجب أن يكون أكبر من صفر';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    p_operation_id,v_company_id,p_return_kind||'_return.create',v_payload_hash,'processing',v_actor
  );

  IF p_return_kind='sales' THEN
    INSERT INTO public.sales_returns(
      company_id,customer_id,invoice_id,original_invoice_id,return_number,date,return_date,
      subtotal,tax_amount,total,notes,created_by,bonus_amount,currency,exchange_rate,
      party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,total_amount,
      reason,status
    )
    SELECT v_company_id,p.customer_id,v_source_id,v_source_id,NULL,v_date,v_date,
      v_subtotal,v_tax,v_total,NULL,v_actor,v_bonus,v_currency,v_rate,
      v_party_id,v_period_id,v_cash_box_id,v_warehouse_id,v_branch_id,v_discount,v_total,
      NULLIF(v_header->>'reason',''),'completed'
    FROM public.parties p WHERE p.id=v_party_id
    RETURNING id,return_number INTO v_return_id,v_return_number;
  ELSE
    INSERT INTO public.purchase_returns(
      company_id,supplier_id,purchase_id,return_number,date,return_date,
      subtotal,tax_amount,total,notes,created_by,bonus_amount,currency,exchange_rate,
      party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,total_amount,
      reason,status
    )
    SELECT v_company_id,p.supplier_id,v_source_id,NULL,v_date,v_date,
      v_subtotal,v_tax,v_total,NULL,v_actor,v_bonus,v_currency,v_rate,
      v_party_id,v_period_id,v_cash_box_id,v_warehouse_id,v_branch_id,v_discount,v_total,
      NULLIF(v_header->>'reason',''),'completed'
    FROM public.parties p WHERE p.id=v_party_id
    RETURNING id,return_number INTO v_return_id,v_return_number;
  END IF;

  -- Keep source-row locks in the same order across concurrent multi-line returns.
  FOR v_item IN
    SELECT value
    FROM jsonb_array_elements(p_payload->'items')
    ORDER BY value->>'source_item_id'
  LOOP
    v_product_id := NULLIF(v_item->>'product_id','')::uuid;
    v_source_item_id := NULLIF(v_item->>'source_item_id','')::uuid;
    v_quantity := (v_item->>'quantity')::numeric;
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price','')::numeric,0);
    v_line_discount := COALESCE(NULLIF(v_item->>'discount_amount','')::numeric,0);
    v_line_tax := COALESCE(NULLIF(v_item->>'tax_amount','')::numeric,0);
    v_line_total := COALESCE(NULLIF(v_item->>'total','')::numeric,
      v_quantity*v_unit_price-v_line_discount+v_line_tax);

    IF p_return_kind='sales' THEN
      INSERT INTO public.sales_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now()
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
    ELSE
      INSERT INTO public.purchase_return_items(
        return_id,product_id,source_item_id,product_name,quantity,unit_price,
        discount_amount,tax_amount,total,reason,created_at
      ) VALUES (
        v_return_id,v_product_id,v_source_item_id,v_item->>'product_name',v_quantity,v_unit_price,
        v_line_discount,v_line_tax,v_line_total,NULLIF(v_item->>'reason',''),now()
      ) RETURNING id,cost_per_unit_base INTO v_line_id,v_cost;
    END IF;

    v_return_cost_total := v_return_cost_total + (v_quantity * COALESCE(v_cost,0));

    IF v_product_id IS NOT NULL THEN
      INSERT INTO public.stock_movements(
        company_id,product_id,warehouse_id,type,quantity,reference_id,reference_type,
        movement_number,unit_cost,unit_price,notes,created_by,period_id,
        branch_id,reference_line_id
      ) VALUES (
        v_company_id,v_product_id,v_warehouse_id,
        CASE WHEN p_return_kind='sales' THEN 'return_in' ELSE 'return_out' END,
        v_quantity,v_return_id,
        CASE WHEN p_return_kind='sales' THEN 'sales_return' ELSE 'purchase_return' END,
        'RET-'||replace(v_return_id::text,'-','')||'-'||replace(v_line_id::text,'-',''),
        COALESCE(v_cost,0),v_unit_price,
        'Return '||v_return_number,v_actor,
        v_period_id,v_branch_id,v_line_id
      );
    END IF;
  END LOOP;

  -- Build balanced base-currency journal lines. Cash movements exist only as journal details.
  SELECT id INTO v_return_account_id FROM public.chart_of_accounts
  WHERE company_id=v_company_id AND code=CASE WHEN p_return_kind='sales' THEN '4010' ELSE '5010' END
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_return_account_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب مردودات المبيعات/المشتريات غير مهيأ';
  END IF;

  IF v_cash_box_id IS NOT NULL THEN
    SELECT account_id INTO v_cash_account_id FROM public.cash_boxes
    WHERE id=v_cash_box_id AND company_id=v_company_id;
    v_party_account_id := v_cash_account_id;
  ELSE
    SELECT CASE WHEN p_return_kind='sales' THEN customer_account_id ELSE supplier_account_id END
      INTO v_party_account_id FROM public.parties
    WHERE id=v_party_id AND company_id=v_company_id;
    IF v_party_account_id IS NULL THEN
      SELECT id INTO v_party_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id
        AND code=CASE WHEN p_return_kind='sales' THEN '1300' ELSE '2100' END
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true)
      LIMIT 1;
    END IF;
  END IF;
  IF v_party_account_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='تعذر تحديد الحساب المقابل للطرف أو الصندوق';
  END IF;

  v_total_base := round(v_total/v_rate,2);
  v_tax_base := round(v_tax/v_rate,2);
  -- Header total is already net of discount; do not deduct it a second time.
  v_net_base := v_total_base-v_tax_base;
  v_credit_base := v_total_base;

  IF p_return_kind='sales' THEN
    SELECT id INTO v_tax_account_id FROM public.chart_of_accounts
    WHERE company_id=v_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_net_base>0 THEN
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_return_account_id,'debit',v_net_base,'credit',0,
        'description','مرتجع مبيعات - '||v_return_number));
    END IF;
    IF v_tax_base>0 THEN
      IF v_tax_account_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب ضريبة المبيعات غير مهيأ';
      END IF;
      v_details := v_details || jsonb_build_array(jsonb_build_object(
        'account_id',v_tax_account_id,'debit',v_tax_base,'credit',0,
        'description','ضريبة مرتجع - '||v_return_number));
    END IF;
    IF v_return_cost_total > 0 THEN
      SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='1200' AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
      SELECT id INTO v_cogs_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='5000' AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
      IF v_inventory_account_id IS NULL OR v_cogs_account_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب المخزون أو تكلفة المبيعات غير مهيأ لعكس تكلفة المرتجع';
      END IF;
      v_details := v_details || jsonb_build_array(
        jsonb_build_object('account_id',v_inventory_account_id,'debit',round(v_return_cost_total,2),'credit',0,'description','إعادة تكلفة مخزون مرتجع المبيعات - '||v_return_number),
        jsonb_build_object('account_id',v_cogs_account_id,'debit',0,'credit',round(v_return_cost_total,2),'description','عكس تكلفة المبيعات للمرتجع - '||v_return_number));
    END IF;
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_party_account_id,'debit',0,'credit',v_credit_base,
      'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
      'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'customer' ELSE NULL END,
      'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
      'description','رد قيمة مرتجع المبيعات - '||v_return_number));
  ELSE
    SELECT id INTO v_inventory_account_id FROM public.chart_of_accounts
    WHERE company_id=v_company_id AND code='1200' AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_inventory_account_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب المخزون 1200 غير مهيأ لمرتجع المشتريات'; END IF;
    IF v_tax_base>0 THEN
      SELECT id INTO v_vat_input_account_id FROM public.chart_of_accounts
      WHERE company_id=v_company_id AND code='2145' AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
      IF v_vat_input_account_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب ضريبة مدخلات المشتريات 2145 غير مهيأ'; END IF;
    END IF;
    v_purchase_variance:=round(v_total_base-v_tax_base-v_return_cost_total,2);
    v_details:=jsonb_build_array(
      jsonb_build_object('account_id',v_party_account_id,'debit',v_total_base,'credit',0,
       'party_id',CASE WHEN v_cash_box_id IS NULL THEN v_party_id::text ELSE NULL END,
       'party_type',CASE WHEN v_cash_box_id IS NULL THEN 'supplier' ELSE NULL END,
       'cash_box_id',CASE WHEN v_cash_box_id IS NOT NULL THEN v_cash_box_id::text ELSE NULL END,
       'description','مرتجع مشتريات - '||v_return_number),
      jsonb_build_object('account_id',v_inventory_account_id,'debit',0,'credit',round(v_return_cost_total,2),
       'description','تخفيض المخزون بسبب مرتجع مشتريات - '||v_return_number));
    IF v_tax_base>0 THEN
      v_details:=v_details||jsonb_build_array(jsonb_build_object('account_id',v_vat_input_account_id,'debit',0,'credit',v_tax_base,
       'description','عكس ضريبة مدخلات المشتريات - '||v_return_number));
    END IF;
    IF v_purchase_variance>0 THEN
      v_details:=v_details||jsonb_build_array(jsonb_build_object('account_id',v_return_account_id,'debit',0,'credit',v_purchase_variance,
       'description','فرق تسوية مردودات المشتريات - '||v_return_number));
    ELSIF v_purchase_variance<0 THEN
      v_details:=v_details||jsonb_build_array(jsonb_build_object('account_id',v_return_account_id,'debit',abs(v_purchase_variance),'credit',0,
       'description','فرق تكلفة مردودات المشتريات - '||v_return_number));
    END IF;
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    v_company_id,v_period_id,v_date,
    CASE WHEN p_return_kind='sales' THEN 'مرتجع مبيعات رقم ' ELSE 'مرتجع مشتريات رقم ' END||v_return_number,
    v_return_number,v_actor,'ADJUSTMENT',v_details,v_base_currency,1,
    v_cash_box_id,NULL,v_branch_id,v_party_id,
    p_return_kind||'-return:'||v_return_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل ترحيل القيد المحاسبي للمرتجع';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;
  -- Persist the exact posting link on the document header for later audited reversal.
  IF p_return_kind='sales' THEN
    UPDATE public.sales_returns SET journal_entry_id=v_journal_id WHERE id=v_return_id AND company_id=v_company_id;
  ELSE
    UPDATE public.purchase_returns SET journal_entry_id=v_journal_id WHERE id=v_return_id AND company_id=v_company_id;
  END IF;

  IF v_cash_box_id IS NULL THEN
    INSERT INTO public.party_transactions (
      party_id,reference_id,reference_type,reference_number,amount,type,
      transaction_date,description,is_posted,posted_at,posted_by,
      company_id,created_at,updated_at
    ) VALUES (
      v_party_id,v_return_id,p_return_kind||'_return',v_return_number,v_total_base,
      CASE WHEN p_return_kind='sales' THEN 'credit' ELSE 'debit' END,
      v_date,CASE WHEN p_return_kind='sales' THEN 'مرتجع مبيعات ' ELSE 'مرتجع مشتريات ' END||v_return_number,
      true,now(),v_actor,v_company_id,now(),now()
    );
  END IF;

  v_result := jsonb_build_object(
    'success',true,
    'return_id',v_return_id,
    'return_number',v_return_number,
    'journal_entry_id',v_journal_id,
    'document_id',v_return_id,
    'document_number',v_return_number,
    'duplicate',false
  );
  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id;

  RETURN v_result;
END;
$function$;
