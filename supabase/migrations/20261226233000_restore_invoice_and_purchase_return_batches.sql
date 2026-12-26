BEGIN;

CREATE OR REPLACE FUNCTION public.allocate_document_return_source_batches_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_source_item_id uuid;
  v_source_document_id uuid;
  v_source_reference_type text;
  v_source_movement_type text;
  v_return_reference_type text;
  v_source_direction text;
  v_direction text;
  v_source_movement_id uuid;
  v_source_movement_quantity numeric;
  v_source_allocated numeric;
  v_untracked_available numeric;
  v_return_item_quantity numeric;
  v_prior_return_quantity numeric;
  v_prior_allocated_quantity numeric;
  v_already_returned numeric;
  v_returnable numeric;
  v_remaining numeric;
  v_allocated_total numeric:=0;
  v_cost_total numeric:=0;
  v_allocation record;
  v_movement_count integer;
BEGIN
  SELECT d.direction INTO v_direction
  FROM public.movement_type_direction d WHERE d.type=NEW.type;
  IF v_direction IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Unknown stock movement direction';
  END IF;

  IF NEW.reference_type='pos_return' AND NEW.type='return_in' THEN
    v_return_reference_type:='pos_return';
    v_source_reference_type:='pos_transaction';
    v_source_movement_type:='sale_out';
    v_source_direction:='out';
    SELECT ri.source_item_id,r.original_transaction_id,ri.quantity
      INTO v_source_item_id,v_source_document_id,v_return_item_quantity
    FROM public.pos_return_items ri JOIN public.pos_returns r ON r.id=ri.return_id
    WHERE ri.id=NEW.reference_line_id AND r.id=NEW.reference_id
      AND r.company_id=NEW.company_id
    FOR UPDATE OF ri,r;

  ELSIF NEW.reference_type='sales_return' AND NEW.type='return_in' THEN
    v_return_reference_type:='sales_return';
    v_source_reference_type:='sale';
    v_source_movement_type:='sale_out';
    v_source_direction:='out';
    SELECT ri.source_item_id,COALESCE(r.original_invoice_id,r.invoice_id),ri.quantity
      INTO v_source_item_id,v_source_document_id,v_return_item_quantity
    FROM public.sales_return_items ri JOIN public.sales_returns r ON r.id=ri.return_id
    WHERE ri.id=NEW.reference_line_id AND r.id=NEW.reference_id
      AND r.company_id=NEW.company_id
    FOR UPDATE OF ri,r;

  ELSIF NEW.reference_type='purchase_return' AND NEW.type='return_out' THEN
    v_return_reference_type:='purchase_return';
    v_source_reference_type:='purchase';
    v_source_movement_type:='purchase_in';
    v_source_direction:='in';
    SELECT ri.source_item_id,r.purchase_id,ri.quantity
      INTO v_source_item_id,v_source_document_id,v_return_item_quantity
    FROM public.purchase_return_items ri JOIN public.purchase_returns r ON r.id=ri.return_id
    WHERE ri.id=NEW.reference_line_id AND r.id=NEW.reference_id
      AND r.company_id=NEW.company_id
    FOR UPDATE OF ri,r;
  ELSE
    RETURN NEW;
  END IF;

  IF NOT FOUND OR v_source_item_id IS NULL OR v_source_document_id IS NULL
     OR v_return_item_quantity IS NULL OR abs(v_return_item_quantity-NEW.quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='Return movement does not match its source document line and quantity';
  END IF;

  INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity,updated_at)
  VALUES(NEW.company_id,NEW.product_id,NEW.warehouse_id,0,now())
  ON CONFLICT(company_id,product_id,warehouse_id) DO NOTHING;
  PERFORM 1 FROM public.product_stock ps
  WHERE ps.company_id=NEW.company_id AND ps.product_id=NEW.product_id
    AND ps.warehouse_id=NEW.warehouse_id FOR UPDATE;

  SELECT count(*),(array_agg(sm.id))[1],(array_agg(sm.quantity))[1]
    INTO v_movement_count,v_source_movement_id,v_source_movement_quantity
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id
    AND sm.reference_type=v_source_reference_type
    AND sm.reference_id=v_source_document_id
    AND sm.reference_line_id=v_source_item_id
    AND sm.type IN (v_source_movement_type,CASE WHEN v_source_reference_type='purchase' THEN 'in' ELSE v_source_movement_type END)
    AND sm.product_id=NEW.product_id
    AND sm.warehouse_id=NEW.warehouse_id;
  IF v_movement_count<>1 OR v_source_movement_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Original document line does not have exactly one matching stock movement; return is blocked for reconciliation';
  END IF;

  SELECT COALESCE(sum(a.quantity),0) INTO v_source_allocated
  FROM public.stock_movement_batch_allocations a
  WHERE a.stock_movement_id=v_source_movement_id
    AND a.direction=v_source_direction;

  -- Historical source movements without batch records remain explicitly untracked.
  IF v_source_allocated=0 THEN
    IF v_return_reference_type='pos_return' AND EXISTS (
      SELECT 1 FROM public.pos_return_items ri JOIN public.pos_returns r ON r.id=ri.return_id
      WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Previous untracked POS returns require reconciliation';
    ELSIF v_return_reference_type='sales_return' AND EXISTS (
      SELECT 1 FROM public.sales_return_items ri JOIN public.sales_returns r ON r.id=ri.return_id
      WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Previous untracked sales returns require reconciliation';
    ELSIF v_return_reference_type='purchase_return' AND EXISTS (
      SELECT 1 FROM public.purchase_return_items ri JOIN public.purchase_returns r ON r.id=ri.return_id
      WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Previous untracked purchase returns require reconciliation';
    END IF;

    IF v_direction='out' THEN
      SELECT COALESCE(sum(CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END),0)
        INTO v_untracked_available
      FROM public.stock_movement_batch_allocations a
      WHERE a.company_id=NEW.company_id AND a.product_id=NEW.product_id
        AND a.warehouse_id=NEW.warehouse_id AND a.batch_id IS NULL;
      IF v_untracked_available+0.000001<NEW.quantity THEN
        RAISE EXCEPTION USING ERRCODE='P0001',
          MESSAGE='لا يوجد رصيد تاريخي غير متتبع كافٍ لإرجاع فاتورة الشراء؛ يلزم تسوية مصدر المخزون أولاً';
      END IF;
    END IF;
    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,NULL,
      v_direction,NEW.quantity,GREATEST(COALESCE(NEW.unit_cost,0),0),'legacy_untracked'
    );
    RETURN NEW;
  END IF;

  IF abs(v_source_allocated-v_source_movement_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Original stock movement has incomplete batch allocations; return cannot be allocated safely';
  END IF;

  -- All earlier non-cancelled returns must have matching batch allocations.
  IF v_return_reference_type='pos_return' THEN
    SELECT COALESCE(sum(ri.quantity),0) INTO v_prior_return_quantity
    FROM public.pos_return_items ri JOIN public.pos_returns r ON r.id=ri.return_id
    WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    SELECT COALESCE(sum(a.quantity),0) INTO v_prior_allocated_quantity
    FROM public.stock_movement_batch_allocations a
    JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
    JOIN public.pos_return_items ri ON ri.id=sm.reference_line_id
    JOIN public.pos_returns r ON r.id=ri.return_id
    WHERE sm.reference_type='pos_return' AND ri.source_item_id=v_source_item_id
      AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
  ELSIF v_return_reference_type='sales_return' THEN
    SELECT COALESCE(sum(ri.quantity),0) INTO v_prior_return_quantity
    FROM public.sales_return_items ri JOIN public.sales_returns r ON r.id=ri.return_id
    WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    SELECT COALESCE(sum(a.quantity),0) INTO v_prior_allocated_quantity
    FROM public.stock_movement_batch_allocations a
    JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
    JOIN public.sales_return_items ri ON ri.id=sm.reference_line_id
    JOIN public.sales_returns r ON r.id=ri.return_id
    WHERE sm.reference_type='sales_return' AND ri.source_item_id=v_source_item_id
      AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
  ELSE
    SELECT COALESCE(sum(ri.quantity),0) INTO v_prior_return_quantity
    FROM public.purchase_return_items ri JOIN public.purchase_returns r ON r.id=ri.return_id
    WHERE ri.source_item_id=v_source_item_id AND ri.id<>NEW.reference_line_id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    SELECT COALESCE(sum(a.quantity),0) INTO v_prior_allocated_quantity
    FROM public.stock_movement_batch_allocations a
    JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
    JOIN public.purchase_return_items ri ON ri.id=sm.reference_line_id
    JOIN public.purchase_returns r ON r.id=ri.return_id
    WHERE sm.reference_type='purchase_return' AND ri.source_item_id=v_source_item_id
      AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
  END IF;
  IF abs(v_prior_return_quantity-v_prior_allocated_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='An earlier return is missing its source batch allocation; new returns are blocked pending reconciliation';
  END IF;

  FOR v_allocation IN
    SELECT a.batch_id,a.quantity,a.unit_cost
    FROM public.stock_movement_batch_allocations a
    WHERE a.stock_movement_id=v_source_movement_id
      AND a.direction=v_source_direction
    ORDER BY a.id
  LOOP
    IF v_return_reference_type='pos_return' THEN
      SELECT COALESCE(sum(a.quantity),0) INTO v_already_returned
      FROM public.stock_movement_batch_allocations a
      JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
      JOIN public.pos_return_items ri ON ri.id=sm.reference_line_id
      JOIN public.pos_returns r ON r.id=ri.return_id
      WHERE sm.reference_type='pos_return' AND ri.source_item_id=v_source_item_id
        AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
        AND a.batch_id IS NOT DISTINCT FROM v_allocation.batch_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    ELSIF v_return_reference_type='sales_return' THEN
      SELECT COALESCE(sum(a.quantity),0) INTO v_already_returned
      FROM public.stock_movement_batch_allocations a
      JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
      JOIN public.sales_return_items ri ON ri.id=sm.reference_line_id
      JOIN public.sales_returns r ON r.id=ri.return_id
      WHERE sm.reference_type='sales_return' AND ri.source_item_id=v_source_item_id
        AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
        AND a.batch_id IS NOT DISTINCT FROM v_allocation.batch_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    ELSE
      SELECT COALESCE(sum(a.quantity),0) INTO v_already_returned
      FROM public.stock_movement_batch_allocations a
      JOIN public.stock_movements sm ON sm.id=a.stock_movement_id
      JOIN public.purchase_return_items ri ON ri.id=sm.reference_line_id
      JOIN public.purchase_returns r ON r.id=ri.return_id
      WHERE sm.reference_type='purchase_return' AND ri.source_item_id=v_source_item_id
        AND ri.id<>NEW.reference_line_id AND a.direction=v_direction
        AND a.batch_id IS NOT DISTINCT FROM v_allocation.batch_id
        AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');
    END IF;

    v_returnable:=GREATEST(v_allocation.quantity-v_already_returned,0);
    v_remaining:=NEW.quantity-v_allocated_total;
    EXIT WHEN v_remaining<=0;
    v_returnable:=LEAST(v_returnable,v_remaining);
    IF v_returnable<=0 THEN CONTINUE; END IF;

    IF v_direction='out' THEN
      SELECT COALESCE(sum(CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END),0)
        INTO v_prior_allocated_quantity
      FROM public.stock_movement_batch_allocations a
      WHERE a.company_id=NEW.company_id AND a.product_id=NEW.product_id
        AND a.warehouse_id=NEW.warehouse_id AND a.batch_id IS NOT DISTINCT FROM v_allocation.batch_id;
      IF v_prior_allocated_quantity+0.000001<v_returnable THEN
        RAISE EXCEPTION USING ERRCODE='P0001',
          MESSAGE='The original purchase batch no longer has enough stock for this return';
      END IF;
    END IF;

    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,v_allocation.batch_id,
      v_direction,v_returnable,v_allocation.unit_cost,
      CASE WHEN v_allocation.batch_id IS NULL THEN 'legacy_untracked'
        WHEN v_direction='in' THEN 'receipt'
        WHEN EXISTS(SELECT 1 FROM public.product_batches pb
          WHERE pb.id=v_allocation.batch_id AND pb.expiry_date IS NOT NULL) THEN 'fefo'
        ELSE 'fifo' END
    );
    v_allocated_total:=v_allocated_total+v_returnable;
    v_cost_total:=v_cost_total+(v_returnable*v_allocation.unit_cost);
  END LOOP;

  IF abs(v_allocated_total-NEW.quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Return quantity exceeds the unreturned quantity of its original batches';
  END IF;
  IF v_allocated_total>0 THEN
    NEW.unit_cost:=round(v_cost_total/v_allocated_total,6);
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS a_stock_movement_pos_return_batches ON public.stock_movements;
DROP TRIGGER IF EXISTS a_stock_movement_document_return_batches ON public.stock_movements;
CREATE TRIGGER a_stock_movement_document_return_batches
BEFORE INSERT ON public.stock_movements
FOR EACH ROW EXECUTE FUNCTION public.allocate_document_return_source_batches_v1();

REVOKE ALL ON FUNCTION public.allocate_document_return_source_batches_v1() FROM PUBLIC,anon,authenticated;

COMMIT;
