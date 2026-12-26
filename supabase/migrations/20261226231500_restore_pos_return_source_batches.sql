BEGIN;

CREATE OR REPLACE FUNCTION public.allocate_pos_return_source_batches_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_source_item_id uuid;
  v_original_transaction_id uuid;
  v_sold_quantity numeric;
  v_sale_movement_id uuid;
  v_sale_movement_quantity numeric;
  v_source_allocated numeric;
  v_prior_returned numeric;
  v_prior_return_item_quantity numeric;
  v_prior_allocated_quantity numeric;
  v_remaining numeric;
  v_returnable numeric;
  v_allocation record;
  v_already_returned numeric;
  v_cost_total numeric:=0;
  v_allocated_total numeric:=0;
BEGIN
  IF NEW.type IS DISTINCT FROM 'return_in'
     OR NEW.reference_type IS DISTINCT FROM 'pos_return' THEN
    RETURN NEW;
  END IF;

  IF NEW.reference_line_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='POS return stock movement must reference its return item';
  END IF;

  SELECT ri.source_item_id,r.original_transaction_id,ri.quantity
    INTO v_source_item_id,v_original_transaction_id,v_remaining
  FROM public.pos_return_items ri
  JOIN public.pos_returns r ON r.id=ri.return_id
  WHERE ri.id=NEW.reference_line_id AND r.id=NEW.reference_id
    AND r.company_id=NEW.company_id
  FOR UPDATE OF ri,r;
  IF NOT FOUND OR v_source_item_id IS NULL OR v_original_transaction_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='POS return item does not identify its original sale line';
  END IF;

  SELECT i.quantity INTO v_sold_quantity
  FROM public.pos_transaction_items i
  WHERE i.id=v_source_item_id AND i.transaction_id=v_original_transaction_id
    AND i.product_id=NEW.product_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='POS return source line does not match original sale product';
  END IF;

  SELECT sm.id,sm.quantity INTO v_sale_movement_id,v_sale_movement_quantity
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id
    AND sm.reference_type='pos_transaction'
    AND sm.reference_id=v_original_transaction_id
    AND sm.reference_line_id=v_source_item_id
    AND sm.type='sale_out'
  FOR UPDATE;
  IF NOT FOUND OR abs(v_sale_movement_quantity-v_sold_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Original POS sale stock movement is missing or does not match source line quantity';
  END IF;

  SELECT COALESCE(sum(a.quantity),0) INTO v_source_allocated
  FROM public.stock_movement_batch_allocations a
  WHERE a.stock_movement_id=v_sale_movement_id AND a.direction='out';

  -- Historical movements created before batch tracking have no allocation rows.
  -- Preserve those as explicitly untracked; never fabricate a historical batch.
  IF v_source_allocated=0 THEN
    IF EXISTS (
      SELECT 1 FROM public.pos_return_items prior_item
      JOIN public.pos_returns prior_return ON prior_return.id=prior_item.return_id
      WHERE prior_item.source_item_id=v_source_item_id
        AND prior_item.id<>NEW.reference_line_id
        AND COALESCE(prior_return.status,'completed') NOT IN ('cancelled','canceled','voided')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='Previous untracked returns exist for this sale line; batch restoration requires manual reconciliation';
    END IF;
    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,NULL,
      'in',NEW.quantity,GREATEST(COALESCE(NEW.unit_cost,0),0),'legacy_untracked'
    );
    RETURN NEW;
  END IF;

  IF abs(v_source_allocated-v_sale_movement_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Original POS sale batch allocations are incomplete; exact return allocation is unsafe';
  END IF;

  SELECT COALESCE(sum(prior_item.quantity),0)
    INTO v_prior_return_item_quantity
  FROM public.pos_return_items prior_item
  JOIN public.pos_returns prior_return ON prior_return.id=prior_item.return_id
  WHERE prior_item.source_item_id=v_source_item_id
    AND prior_item.id<>NEW.reference_line_id
    AND COALESCE(prior_return.status,'completed') NOT IN ('cancelled','canceled','voided');

  SELECT COALESCE(sum(a.quantity),0)
    INTO v_prior_allocated_quantity
  FROM public.stock_movement_batch_allocations a
  JOIN public.stock_movements prior_movement ON prior_movement.id=a.stock_movement_id
  JOIN public.pos_return_items prior_item ON prior_item.id=prior_movement.reference_line_id
  JOIN public.pos_returns prior_return ON prior_return.id=prior_item.return_id
  WHERE prior_movement.reference_type='pos_return'
    AND prior_item.source_item_id=v_source_item_id
    AND prior_item.id<>NEW.reference_line_id
    AND a.direction='in'
    AND COALESCE(prior_return.status,'completed') NOT IN ('cancelled','canceled','voided');
  IF abs(v_prior_return_item_quantity-v_prior_allocated_quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='A previous POS return has no exact batch allocation; new returns are blocked until reconciliation';
  END IF;

  FOR v_allocation IN
    SELECT a.batch_id,a.quantity,a.unit_cost
    FROM public.stock_movement_batch_allocations a
    WHERE a.stock_movement_id=v_sale_movement_id AND a.direction='out'
    ORDER BY a.id
  LOOP
    SELECT COALESCE(sum(ra.quantity),0) INTO v_already_returned
    FROM public.stock_movement_batch_allocations ra
    JOIN public.stock_movements rm ON rm.id=ra.stock_movement_id
    JOIN public.pos_return_items ri ON ri.id=rm.reference_line_id
    JOIN public.pos_returns rr ON rr.id=ri.return_id
    WHERE rm.reference_type='pos_return'
      AND ri.source_item_id=v_source_item_id
      AND ri.id<>NEW.reference_line_id
      AND ra.direction='in'
      AND ra.batch_id IS NOT DISTINCT FROM v_allocation.batch_id
      AND COALESCE(rr.status,'completed') NOT IN ('cancelled','canceled','voided');

    v_returnable:=GREATEST(v_allocation.quantity-v_already_returned,0);
    IF v_returnable<=0 THEN CONTINUE; END IF;
    v_remaining:=NEW.quantity-v_allocated_total;
    EXIT WHEN v_remaining<=0;
    v_returnable:=LEAST(v_returnable,v_remaining);

    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,v_allocation.batch_id,
      'in',v_returnable,v_allocation.unit_cost,
      CASE WHEN v_allocation.batch_id IS NULL THEN 'legacy_untracked' ELSE 'receipt' END
    );
    v_allocated_total:=v_allocated_total+v_returnable;
    v_cost_total:=v_cost_total+(v_returnable*v_allocation.unit_cost);
  END LOOP;

  IF abs(v_allocated_total-NEW.quantity)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='Returned quantity exceeds the unreturned quantity of its original batch allocations';
  END IF;
  IF v_allocated_total>0 THEN
    NEW.unit_cost:=round(v_cost_total/v_allocated_total,6);
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS a_stock_movement_pos_return_batches ON public.stock_movements;
CREATE TRIGGER a_stock_movement_pos_return_batches
BEFORE INSERT ON public.stock_movements
FOR EACH ROW EXECUTE FUNCTION public.allocate_pos_return_source_batches_v1();

REVOKE ALL ON FUNCTION public.allocate_pos_return_source_batches_v1() FROM PUBLIC,anon,authenticated;

COMMIT;
