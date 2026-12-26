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

  SELECT w.branch_id INTO v_branch
  FROM public.warehouses w
  WHERE w.id=NEW.warehouse_id AND w.company_id=NEW.company_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='المخزن غير تابع للشركة المحددة';
  END IF;
  NEW.branch_id := v_branch;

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
AS $function$
DECLARE rec record; v_dir text; v_delta numeric;
BEGIN
  PERFORM set_config('app.stock_engine','engine',true);
  TRUNCATE public.item_warehouse_stock;
  UPDATE public.product_stock SET quantity=0;
  UPDATE public.products SET quantity=0;
  TRUNCATE public.branch_inventory;
  FOR rec IN
    SELECT sm.*,w.branch_id AS warehouse_branch_id
    FROM public.stock_movements sm JOIN public.warehouses w ON w.id=sm.warehouse_id
    ORDER BY sm.created_at,sm.id
  LOOP
    SELECT direction INTO v_dir FROM public.movement_type_direction WHERE type=rec.type;
    IF v_dir IS NULL THEN CONTINUE; END IF;
    v_delta:=CASE WHEN v_dir='in' THEN rec.quantity ELSE -rec.quantity END;
    INSERT INTO public.product_stock(company_id,product_id,warehouse_id,quantity,updated_at)
    VALUES(rec.company_id,rec.product_id,rec.warehouse_id,v_delta,now())
    ON CONFLICT(company_id,product_id,warehouse_id)
    DO UPDATE SET quantity=product_stock.quantity+v_delta,updated_at=now();
    INSERT INTO public.item_warehouse_stock(product_id,warehouse_id,quantity,updated_at)
    VALUES(rec.product_id,rec.warehouse_id,v_delta,now())
    ON CONFLICT(product_id,warehouse_id)
    DO UPDATE SET quantity=item_warehouse_stock.quantity+v_delta,updated_at=now();
    UPDATE public.products SET quantity=COALESCE(quantity,0)+v_delta
    WHERE id=rec.product_id AND company_id=rec.company_id;
    IF rec.warehouse_branch_id IS NOT NULL THEN
      INSERT INTO public.branch_inventory(branch_id,product_id,warehouse_id,quantity,last_updated)
      VALUES(rec.warehouse_branch_id,rec.product_id,rec.warehouse_id,v_delta,now())
      ON CONFLICT(branch_id,product_id,warehouse_id)
      DO UPDATE SET quantity=branch_inventory.quantity+v_delta,last_updated=now();
    END IF;
  END LOOP;
  WITH signed AS (
    SELECT mv.id,mv.product_id,mv.warehouse_id,mv.created_at,
      mv.quantity*CASE WHEN d.direction='in' THEN 1 ELSE -1 END AS movement_delta
    FROM public.stock_movements mv JOIN public.movement_type_direction d ON d.type=mv.type
  ), running AS (
    SELECT id,movement_delta,COALESCE(SUM(movement_delta) OVER(
      PARTITION BY product_id,warehouse_id ORDER BY created_at,id
      ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0) AS before_qty
    FROM signed
  )
  UPDATE public.stock_movements tgt SET before_quantity=run.before_qty,after_quantity=run.before_qty+run.movement_delta
  FROM running run WHERE tgt.id=run.id;
END;
$function$;
SELECT public.rebuild_stock_caches();
