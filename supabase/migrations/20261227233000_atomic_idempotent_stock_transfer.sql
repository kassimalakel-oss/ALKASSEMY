-- Canonical, atomic, idempotent stock transfer path.
-- All new transfers are recorded in stock_transfers and stock_movements.
-- The two stock movements and their batch allocations commit or roll back together.
-- This migration does not alter RLS policies and is not applied to production here.

ALTER TABLE public.stock_transfers
  ADD COLUMN IF NOT EXISTS company_id uuid,
  ADD COLUMN IF NOT EXISTS from_warehouse_id uuid,
  ADD COLUMN IF NOT EXISTS to_warehouse_id uuid,
  ADD COLUMN IF NOT EXISTS operation_id uuid,
  ADD COLUMN IF NOT EXISTS period_id uuid,
  ADD COLUMN IF NOT EXISTS from_movement_id uuid,
  ADD COLUMN IF NOT EXISTS to_movement_id uuid;

CREATE UNIQUE INDEX IF NOT EXISTS stock_transfers_operation_id_uidx
  ON public.stock_transfers(operation_id)
  WHERE operation_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS stock_transfers_from_movement_uidx
  ON public.stock_transfers(from_movement_id)
  WHERE from_movement_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS stock_transfers_to_movement_uidx
  ON public.stock_transfers(to_movement_id)
  WHERE to_movement_id IS NOT NULL;

DO $constraints$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_company_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_company_id_fkey
      FOREIGN KEY (company_id) REFERENCES public.companies(id) ON DELETE CASCADE;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_from_warehouse_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_from_warehouse_id_fkey
      FOREIGN KEY (from_warehouse_id) REFERENCES public.warehouses(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_to_warehouse_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_to_warehouse_id_fkey
      FOREIGN KEY (to_warehouse_id) REFERENCES public.warehouses(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_period_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_period_id_fkey
      FOREIGN KEY (period_id) REFERENCES public.fiscal_periods(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_from_movement_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_from_movement_id_fkey
      FOREIGN KEY (from_movement_id) REFERENCES public.stock_movements(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_transfers_to_movement_id_fkey'
                 AND conrelid='public.stock_transfers'::regclass) THEN
    ALTER TABLE public.stock_transfers
      ADD CONSTRAINT stock_transfers_to_movement_id_fkey
      FOREIGN KEY (to_movement_id) REFERENCES public.stock_movements(id) ON DELETE RESTRICT;
  END IF;
END;
$constraints$;

ALTER TABLE public.stock_movement_batch_allocations
  DROP CONSTRAINT IF EXISTS stock_movement_batch_allocations_allocation_method_check;
ALTER TABLE public.stock_movement_batch_allocations
  ADD CONSTRAINT stock_movement_batch_allocations_allocation_method_check
  CHECK (allocation_method = ANY (ARRAY[
    'receipt'::text, 'fefo'::text, 'fifo'::text,
    'legacy_untracked'::text, 'transfer'::text
  ]));

-- Prevent direct client-side INSERTs of either half of a transfer.
-- The canonical RPC creates the header and processing inbox row first, so
-- only those transaction-scoped records authorize the paired movements.
CREATE OR REPLACE FUNCTION public.guard_stock_transfer_movement_write_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog','public','auth','pg_temp'
AS $guard$
DECLARE
  v_transfer public.stock_transfers%ROWTYPE;
  v_actor uuid;
BEGIN
  IF NEW.type NOT IN ('transfer_out','transfer_in') THEN
    RETURN NEW;
  END IF;
  v_actor:=auth.uid();
  IF NEW.reference_type IS DISTINCT FROM 'transfer'
     OR NEW.reference_id IS NULL OR v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='حركات التحويل لا تُنشأ إلا عبر مسار التحويل الذري الموحد';
  END IF;

  SELECT st.* INTO v_transfer
  FROM public.stock_transfers st
  JOIN public.offline_operation_inbox oi
    ON oi.operation_id=st.operation_id
  WHERE st.id=NEW.reference_id
    AND st.company_id=NEW.company_id
    AND st.product_id=NEW.product_id
    AND st.quantity=NEW.quantity
    AND st.user_id=v_actor
    AND oi.company_id=st.company_id
    AND oi.operation_type='stock_transfer.apply'
    AND oi.created_by=v_actor
    AND oi.status='processing'
  FOR UPDATE OF st;

  IF NOT FOUND OR
     (NEW.type='transfer_out' AND NEW.warehouse_id IS DISTINCT FROM v_transfer.from_warehouse_id)
     OR (NEW.type='transfer_in' AND NEW.warehouse_id IS DISTINCT FROM v_transfer.to_warehouse_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='مرجع حركة التحويل غير مطابق لمستند التحويل الجاري';
  END IF;
  RETURN NEW;
END;
$guard$;

REVOKE ALL ON FUNCTION public.guard_stock_transfer_movement_write_v1()
  FROM PUBLIC,anon,authenticated;
DROP TRIGGER IF EXISTS a0_guard_stock_transfer_movement_write ON public.stock_movements;
CREATE TRIGGER a0_guard_stock_transfer_movement_write
  BEFORE INSERT ON public.stock_movements
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_stock_transfer_movement_write_v1();

CREATE OR REPLACE FUNCTION public.sync_stock_transfer_v1(
  p_operation_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid;
  v_company_id uuid;
  v_product_id uuid;
  v_from_warehouse_id uuid;
  v_to_warehouse_id uuid;
  v_period_id uuid;
  v_quantity numeric;
  v_notes text;
  v_payload_hash text;
  v_existing public.offline_operation_inbox%ROWTYPE;
  v_from_branch_id uuid;
  v_to_branch_id uuid;
  v_lock_warehouse_id uuid;
  v_source_quantity numeric;
  v_destination_quantity numeric;
  v_product_source_quantity numeric;
  v_product_destination_quantity numeric;
  v_source_branch_quantity numeric;
  v_destination_branch_quantity numeric;
  v_source_cost numeric;
  v_allocated_quantity numeric;
  v_allocated_value numeric;
  v_transfer_id uuid;
  v_out_movement_id uuid;
  v_in_movement_id uuid;
  v_movement_number text;
  v_result jsonb;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='يجب تسجيل الدخول لتنفيذ تحويل المخزون';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='بيانات عملية تحويل المخزون غير صالحة';
  END IF;

  v_company_id := NULLIF(p_payload->>'company_id','')::uuid;
  v_product_id := NULLIF(p_payload->>'product_id','')::uuid;
  v_from_warehouse_id := NULLIF(p_payload->>'from_warehouse_id','')::uuid;
  v_to_warehouse_id := NULLIF(p_payload->>'to_warehouse_id','')::uuid;
  v_period_id := NULLIF(p_payload->>'period_id','')::uuid;
  v_quantity := NULLIF(p_payload->>'quantity','')::numeric;
  v_notes := NULLIF(btrim(p_payload->>'notes'),'');
  IF v_company_id IS NULL OR v_product_id IS NULL
     OR v_from_warehouse_id IS NULL OR v_to_warehouse_id IS NULL
     OR v_from_warehouse_id = v_to_warehouse_id
     OR v_quantity IS NULL OR v_quantity <= 0
     OR v_quantity::text IN ('NaN','Infinity','-Infinity') THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='الشركة والصنف والمخزنان والكمية حقول إلزامية وصالحة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('stock-transfer-operation:'||p_operation_id::text,0)
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id=p_operation_id
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type <> 'stock_transfer.apply'
       OR v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.created_by IS DISTINCT FROM v_actor
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: معرّف التحويل مستخدم ببيانات أو هوية مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='عملية التحويل قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.products p
    WHERE p.id=v_product_id AND p.company_id=v_company_id
      AND p.is_active IS DISTINCT FROM false
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='الصنف غير تابع للشركة أو غير نشط';
  END IF;

  SELECT w.branch_id INTO v_from_branch_id
  FROM public.warehouses w
  WHERE w.id=v_from_warehouse_id AND w.company_id=v_company_id
    AND w.is_active IS DISTINCT FROM false
  FOR SHARE;
  IF NOT FOUND OR v_from_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='مخزن المصدر غير تابع للشركة أو لا يرتبط بفرع نشط';
  END IF;

  SELECT w.branch_id INTO v_to_branch_id
  FROM public.warehouses w
  WHERE w.id=v_to_warehouse_id AND w.company_id=v_company_id
    AND w.is_active IS DISTINCT FROM false
  FOR SHARE;
  IF NOT FOUND OR v_to_branch_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='مخزن الوجهة غير تابع للشركة أو لا يرتبط بفرع نشط';
  END IF;

  PERFORM public.assert_company_branch_write_access(
    v_company_id,v_from_branch_id,v_actor
  );
  PERFORM public.assert_company_branch_write_access(
    v_company_id,v_to_branch_id,v_actor
  );

  IF v_period_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id=v_period_id AND fp.company_id=v_company_id
      AND fp.is_active IS DISTINCT FROM false
      AND fp.is_closed IS DISTINCT FROM true
      AND fp.deleted_at IS NULL
      AND current_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='الفترة المالية لا تتبع الشركة أو ليست مفتوحة';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,
    status,created_by,created_at
  ) VALUES (
    p_operation_id,v_company_id,'stock_transfer.apply',
    v_payload_hash,'processing',v_actor,now()
  );

  -- Use the same advisory-lock namespace as stock adjustments.
  -- Lock both positions in deterministic order, then follow the stock trigger
  -- order (product_stock before item_warehouse_stock) to avoid deadlocks.
  FOR v_lock_warehouse_id IN
    SELECT x.warehouse_id
    FROM (VALUES (v_from_warehouse_id),(v_to_warehouse_id)) x(warehouse_id)
    ORDER BY x.warehouse_id
  LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended(
      'stock-adjustment:'||v_company_id::text||':'||
      v_product_id::text||':'||v_lock_warehouse_id::text,0
    ));
  END LOOP;

  INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity,updated_at)
  VALUES
    (v_company_id,v_product_id,v_from_warehouse_id,0,now()),
    (v_company_id,v_product_id,v_to_warehouse_id,0,now())
  ON CONFLICT(company_id,product_id,warehouse_id) DO NOTHING;

  INSERT INTO public.item_warehouse_stock(product_id,warehouse_id,quantity,updated_at)
  VALUES
    (v_product_id,v_from_warehouse_id,0,now()),
    (v_product_id,v_to_warehouse_id,0,now())
  ON CONFLICT(product_id,warehouse_id) DO NOTHING;

  PERFORM ps.id
  FROM public.product_stock ps
  WHERE ps.company_id=v_company_id AND ps.product_id=v_product_id
    AND ps.warehouse_id IN (v_from_warehouse_id,v_to_warehouse_id)
  ORDER BY ps.warehouse_id
  FOR UPDATE;

  PERFORM s.product_id
  FROM public.item_warehouse_stock s
  WHERE s.product_id=v_product_id
    AND s.warehouse_id IN (v_from_warehouse_id,v_to_warehouse_id)
  ORDER BY s.warehouse_id
  FOR UPDATE;

  SELECT
    COALESCE(max(ps.quantity) FILTER (WHERE ps.warehouse_id=v_from_warehouse_id),0),
    COALESCE(max(ps.quantity) FILTER (WHERE ps.warehouse_id=v_to_warehouse_id),0)
  INTO v_product_source_quantity,v_product_destination_quantity
  FROM public.product_stock ps
  WHERE ps.company_id=v_company_id AND ps.product_id=v_product_id
    AND ps.warehouse_id IN (v_from_warehouse_id,v_to_warehouse_id);

  SELECT
    COALESCE(max(s.quantity) FILTER (WHERE s.warehouse_id=v_from_warehouse_id),0),
    COALESCE(max(s.quantity) FILTER (WHERE s.warehouse_id=v_to_warehouse_id),0)
  INTO v_source_quantity,v_destination_quantity
  FROM public.item_warehouse_stock s
  WHERE s.product_id=v_product_id
    AND s.warehouse_id IN (v_from_warehouse_id,v_to_warehouse_id);

  IF abs(v_product_source_quantity-v_source_quantity)>0.000001
     OR abs(v_product_destination_quantity-v_destination_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='أرصدة المخزون المساعدة غير متطابقة؛ يلزم إجراء مطابقة قبل التحويل';
  END IF;

  SELECT COALESCE(bi.quantity,0) INTO v_source_branch_quantity
  FROM public.branch_inventory bi
  WHERE bi.branch_id=v_from_branch_id AND bi.product_id=v_product_id
    AND bi.warehouse_id=v_from_warehouse_id;
  IF NOT FOUND THEN v_source_branch_quantity:=0; END IF;

  SELECT COALESCE(bi.quantity,0) INTO v_destination_branch_quantity
  FROM public.branch_inventory bi
  WHERE bi.branch_id=v_to_branch_id AND bi.product_id=v_product_id
    AND bi.warehouse_id=v_to_warehouse_id;
  IF NOT FOUND THEN v_destination_branch_quantity:=0; END IF;

  IF abs(v_source_branch_quantity-v_source_quantity)>0.000001
     OR abs(v_destination_branch_quantity-v_destination_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='رصيد الفرع لا يطابق رصيد المخزن؛ يلزم إجراء مطابقة قبل التحويل';
  END IF;

  IF v_source_quantity < v_quantity THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='INSUFFICIENT_STOCK: رصيد مخزن المصدر غير كافٍ لإتمام التحويل';
  END IF;

  v_source_cost := public.get_product_warehouse_average_cost(
    v_company_id,v_product_id,v_from_warehouse_id
  );
  IF v_source_cost IS NULL OR v_source_cost < 0 THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='تكلفة مخزن المصدر غير موثوقة؛ يجب معالجة تسلسل الحركات أولاً';
  END IF;

  INSERT INTO public.stock_transfers(
    product_id,from_branch_id,to_branch_id,quantity,user_id,status,notes,
    company_id,from_warehouse_id,to_warehouse_id,operation_id,period_id
  ) VALUES (
    v_product_id,v_from_branch_id,v_to_branch_id,v_quantity,v_actor,'completed',
    v_notes,v_company_id,v_from_warehouse_id,v_to_warehouse_id,
    p_operation_id,v_period_id
  ) RETURNING id INTO v_transfer_id;

  v_movement_number := 'MV-TRF-'||replace(gen_random_uuid()::text,'-','');
  INSERT INTO public.stock_movements(
    company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,
    reference_type,reference_id,movement_number,notes,created_by,period_id,created_at
  ) VALUES (
    v_company_id,v_product_id,v_from_warehouse_id,v_from_branch_id,
    'transfer_out',v_quantity,v_source_cost,'transfer',v_transfer_id,
    v_movement_number,COALESCE(v_notes,'Stock transfer out'),v_actor,v_period_id,now()
  ) RETURNING id INTO v_out_movement_id;

  SELECT COALESCE(sum(a.quantity),0),
         COALESCE(sum(a.quantity*a.unit_cost),0)
    INTO v_allocated_quantity,v_allocated_value
  FROM public.stock_movement_batch_allocations a
  WHERE a.stock_movement_id=v_out_movement_id AND a.direction='out';

  IF abs(v_allocated_quantity-v_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='تخصيص دفعات حركة الصرف غير مكتمل؛ أُلغي التحويل';
  END IF;

  v_source_cost := round(v_allocated_value / v_allocated_quantity,6);

  INSERT INTO public.stock_movements(
    company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,
    reference_type,reference_id,movement_number,notes,created_by,period_id,created_at
  ) VALUES (
    v_company_id,v_product_id,v_to_warehouse_id,v_to_branch_id,
    'transfer_in',v_quantity,v_source_cost,'transfer',v_transfer_id,
    'MV-TRF-IN-'||replace(gen_random_uuid()::text,'-',''),
    COALESCE(v_notes,'Stock transfer in'),v_actor,v_period_id,now()
  ) RETURNING id INTO v_in_movement_id;

  -- Replace the generic inbound allocation generated by the movement trigger
  -- with an exact copy of the source's batch/cost composition.
  DELETE FROM public.stock_movement_batch_allocations
  WHERE stock_movement_id=v_in_movement_id;

  INSERT INTO public.stock_movement_batch_allocations(
    stock_movement_id,company_id,product_id,warehouse_id,batch_id,
    direction,quantity,unit_cost,allocation_method
  )
  SELECT v_in_movement_id,a.company_id,a.product_id,v_to_warehouse_id,
         a.batch_id,'in',a.quantity,a.unit_cost,
         CASE WHEN a.batch_id IS NULL THEN 'legacy_untracked' ELSE 'transfer' END
  FROM public.stock_movement_batch_allocations a
  WHERE a.stock_movement_id=v_out_movement_id AND a.direction='out';

  IF abs((
    SELECT COALESCE(sum(a.quantity),0)
    FROM public.stock_movement_batch_allocations a
    WHERE a.stock_movement_id=v_in_movement_id AND a.direction='in'
  )-v_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='تخصيص دفعات حركة الاستلام غير مطابق لحركة الصرف؛ أُلغي التحويل';
  END IF;

  UPDATE public.stock_transfers
  SET from_movement_id=v_out_movement_id,
      to_movement_id=v_in_movement_id
  WHERE id=v_transfer_id;

  v_result := jsonb_build_object(
    'success',true,
    'transfer_id',v_transfer_id,
    'from_movement_id',v_out_movement_id,
    'to_movement_id',v_in_movement_id,
    'company_id',v_company_id,
    'product_id',v_product_id,
    'from_warehouse_id',v_from_warehouse_id,
    'to_warehouse_id',v_to_warehouse_id,
    'quantity',v_quantity,
    'unit_cost',v_source_cost,
    'transfer_value',round(v_quantity*v_source_cost,2)
  );

  UPDATE public.offline_operation_inbox
  SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=p_operation_id AND created_by=v_actor
    AND status='processing';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='CONFLICT: تعذر تثبيت نتيجة عملية التحويل';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_stock_transfer_v1(uuid,jsonb)
  FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_stock_transfer_v1(uuid,jsonb)
  TO authenticated;

-- Retire the old branch_inventory-only path. New transfers must use the
-- canonical stock_movements engine through sync_stock_transfer_v1.
REVOKE ALL ON FUNCTION public.transfer_stock_between_branches(uuid,uuid,uuid,numeric,uuid,text)
  FROM PUBLIC,anon,authenticated;
