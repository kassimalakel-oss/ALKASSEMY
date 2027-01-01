BEGIN;

CREATE OR REPLACE FUNCTION public.allocate_stock_movement_batches_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_direction text;
  v_original record;
  v_original_direction text;
  v_allocation_total numeric;
  v_allocation record;
  v_available numeric;
  v_batch record;
  v_batch_cost numeric;
  v_remaining numeric;
  v_allocated numeric;
  v_tracked_quantity numeric := 0;
  v_tracked_cost numeric := 0;
BEGIN
  SELECT d.direction INTO v_direction
  FROM public.movement_type_direction d
  WHERE d.type=NEW.type;
  IF v_direction IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE=format('Unknown stock movement type for batch allocation: %s',NEW.type);
  END IF;

  -- A prior BEFORE trigger may have inserted an exact source-derived allocation.
  IF EXISTS (
    SELECT 1 FROM public.stock_movement_batch_allocations a
    WHERE a.stock_movement_id=NEW.id
  ) THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity,updated_at)
  VALUES(NEW.company_id,NEW.product_id,NEW.warehouse_id,0,now())
  ON CONFLICT(company_id,product_id,warehouse_id) DO NOTHING;
  PERFORM 1 FROM public.product_stock ps
  WHERE ps.company_id=NEW.company_id AND ps.product_id=NEW.product_id
    AND ps.warehouse_id=NEW.warehouse_id FOR UPDATE;

  -- Reversals must restore/consume the exact batch allocations of the source
  -- movement; they must never run through fresh FEFO/FIFO allocation.
  IF NEW.type IN ('reversal_in','reversal_out') THEN
    IF NEW.reverses_movement_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='Stock reversal requires reverses_movement_id for exact batch restoration';
    END IF;
    SELECT sm.id,sm.company_id,sm.product_id,sm.warehouse_id,sm.quantity,
           sm.batch_id,d.direction
      INTO v_original
    FROM public.stock_movements sm
    JOIN public.movement_type_direction d ON d.type=sm.type
    WHERE sm.id=NEW.reverses_movement_id
    FOR UPDATE OF sm;
    IF NOT FOUND
       OR v_original.company_id IS DISTINCT FROM NEW.company_id
       OR v_original.product_id IS DISTINCT FROM NEW.product_id
       OR v_original.warehouse_id IS DISTINCT FROM NEW.warehouse_id
       OR abs(v_original.quantity-NEW.quantity)>0.000001
       OR (NEW.type='reversal_in' AND v_original.direction<>'out')
       OR (NEW.type='reversal_out' AND v_original.direction<>'in') THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='Stock reversal source does not match company, product, warehouse, direction, and quantity';
    END IF;

    SELECT COALESCE(sum(a.quantity),0) INTO v_allocation_total
    FROM public.stock_movement_batch_allocations a
    WHERE a.stock_movement_id=v_original.id
      AND a.direction=v_original.direction;
    IF abs(v_allocation_total-NEW.quantity)>0.000001 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='Source movement batch allocations are incomplete; exact reversal is unsafe';
    END IF;

    FOR v_allocation IN
      SELECT a.batch_id,a.quantity,a.unit_cost
      FROM public.stock_movement_batch_allocations a
      WHERE a.stock_movement_id=v_original.id
        AND a.direction=v_original.direction
      ORDER BY a.id
    LOOP
      IF NEW.type='reversal_out' THEN
        SELECT COALESCE(sum(
          CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END
        ),0) INTO v_available
        FROM public.stock_movement_batch_allocations a
        WHERE a.company_id=NEW.company_id
          AND a.product_id=NEW.product_id
          AND a.warehouse_id=NEW.warehouse_id
          AND a.batch_id IS NOT DISTINCT FROM v_allocation.batch_id;
        IF v_available+0.000001<v_allocation.quantity THEN
          RAISE EXCEPTION USING ERRCODE='P0001',
            MESSAGE='Cannot reverse receipt: the original batch quantity has already been consumed';
        END IF;
      END IF;

      INSERT INTO public.stock_movement_batch_allocations(
        stock_movement_id,company_id,product_id,warehouse_id,batch_id,
        direction,quantity,unit_cost,allocation_method
      ) VALUES (
        NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,v_allocation.batch_id,
        v_direction,v_allocation.quantity,v_allocation.unit_cost,
        CASE
          WHEN v_allocation.batch_id IS NULL THEN 'legacy_untracked'
          WHEN v_direction='in' THEN 'receipt'
          WHEN EXISTS (
            SELECT 1 FROM public.product_batches pb
            WHERE pb.id=v_allocation.batch_id AND pb.expiry_date IS NOT NULL
          ) THEN 'fefo'
          ELSE 'fifo'
        END
      );
      v_tracked_quantity:=v_tracked_quantity+v_allocation.quantity;
      v_tracked_cost:=v_tracked_cost+(v_allocation.quantity*v_allocation.unit_cost);
    END LOOP;

    IF v_direction='out' AND v_tracked_quantity>0 THEN
      NEW.unit_cost:=round(v_tracked_cost/v_tracked_quantity,6);
    END IF;
    RETURN NEW;
  END IF;

  IF v_direction='in' THEN
    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,NEW.batch_id,
      'in',NEW.quantity,GREATEST(COALESCE(NEW.unit_cost,0),0),
      CASE WHEN NEW.batch_id IS NULL THEN 'legacy_untracked' ELSE 'receipt' END
    );
    RETURN NEW;
  END IF;

  v_remaining:=NEW.quantity;
  FOR v_batch IN
    SELECT pb.id,pb.expiry_date,pb.created_at
    FROM public.product_batches pb
    WHERE pb.company_id=NEW.company_id AND pb.product_id=NEW.product_id
      AND pb.is_active=true
    ORDER BY pb.expiry_date ASC NULLS LAST,pb.created_at ASC NULLS LAST,pb.id
    FOR UPDATE
  LOOP
    EXIT WHEN v_remaining<=0;
    SELECT
      COALESCE(sum(CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END),0),
      CASE WHEN COALESCE(sum(CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END),0)>0
        THEN GREATEST(COALESCE(sum(CASE WHEN a.direction='in'
          THEN a.quantity*a.unit_cost ELSE -a.quantity*a.unit_cost END),0)/
          NULLIF(sum(CASE WHEN a.direction='in' THEN a.quantity ELSE -a.quantity END),0),0)
        ELSE 0 END
    INTO v_available,v_batch_cost
    FROM public.stock_movement_batch_allocations a
    WHERE a.company_id=NEW.company_id AND a.product_id=NEW.product_id
      AND a.warehouse_id=NEW.warehouse_id AND a.batch_id=v_batch.id;
    IF v_available<=0 THEN CONTINUE; END IF;
    v_allocated:=LEAST(v_remaining,v_available);
    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,v_batch.id,
      'out',v_allocated,v_batch_cost,
      CASE WHEN v_batch.expiry_date IS NULL THEN 'fifo' ELSE 'fefo' END
    );
    v_remaining:=v_remaining-v_allocated;
    v_tracked_quantity:=v_tracked_quantity+v_allocated;
    v_tracked_cost:=v_tracked_cost+(v_allocated*v_batch_cost);
  END LOOP;

  IF v_remaining>0 THEN
    INSERT INTO public.stock_movement_batch_allocations(
      stock_movement_id,company_id,product_id,warehouse_id,batch_id,
      direction,quantity,unit_cost,allocation_method
    ) VALUES (
      NEW.id,NEW.company_id,NEW.product_id,NEW.warehouse_id,NULL,
      'out',v_remaining,GREATEST(COALESCE(NEW.unit_cost,0),0),'legacy_untracked'
    );
  END IF;

  IF v_remaining=0 AND v_tracked_quantity=NEW.quantity AND v_tracked_quantity>0 THEN
    NEW.unit_cost:=round(v_tracked_cost/v_tracked_quantity,6);
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.allocate_stock_movement_batches_v1() FROM PUBLIC,anon,authenticated;

COMMIT;
