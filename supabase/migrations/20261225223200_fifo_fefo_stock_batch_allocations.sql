-- FIFO/FEFO allocation for every new outbound stock movement.
-- Historical movements remain explicitly untracked; this migration does not fabricate batches.

CREATE TABLE IF NOT EXISTS public.stock_movement_batch_allocations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  stock_movement_id uuid NOT NULL
    REFERENCES public.stock_movements(id)
    DEFERRABLE INITIALLY DEFERRED,
  company_id uuid NOT NULL,
  product_id uuid NOT NULL,
  warehouse_id uuid NOT NULL,
  batch_id uuid NULL REFERENCES public.product_batches(id) ON DELETE RESTRICT,
  direction text NOT NULL CHECK (direction IN ('in', 'out')),
  quantity numeric(20,6) NOT NULL CHECK (quantity > 0),
  unit_cost numeric(20,6) NOT NULL DEFAULT 0 CHECK (unit_cost >= 0),
  allocation_method text NOT NULL
    CHECK (allocation_method IN ('receipt', 'fefo', 'fifo', 'legacy_untracked')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS stock_batch_allocations_balance_idx
  ON public.stock_movement_batch_allocations
    (company_id, product_id, warehouse_id, batch_id, created_at);

CREATE INDEX IF NOT EXISTS stock_batch_allocations_movement_idx
  ON public.stock_movement_batch_allocations(stock_movement_id);

-- RLS activation and policies are deferred until the final security-hardening phase.
REVOKE ALL ON public.stock_movement_batch_allocations FROM PUBLIC, anon, authenticated;

-- Keep the purchase receipt batch trigger compatible with the legacy inbound type.
CREATE OR REPLACE FUNCTION public.assign_purchase_stock_batch_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_purchase_id uuid;
  v_purchase_number text;
  v_item_product_id uuid;
  v_expiry_date date;
  v_batch_no text;
BEGIN
  IF NEW.type NOT IN ('purchase_in', 'in')
     OR NEW.reference_type IS DISTINCT FROM 'purchase' THEN
    RETURN NEW;
  END IF;

  IF NEW.reference_line_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'Purchase receipt movement must reference its source purchase item';
  END IF;

  SELECT pi.purchase_id, pi.product_id, pi.expiry_date, p.purchase_number
    INTO v_purchase_id, v_item_product_id, v_expiry_date, v_purchase_number
  FROM public.purchase_items pi
  JOIN public.purchases p ON p.id = pi.purchase_id
  WHERE pi.id = NEW.reference_line_id
    AND p.company_id = NEW.company_id;

  IF NOT FOUND OR v_item_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'Purchase item reference does not match the stock movement product/company';
  END IF;

  IF NEW.batch_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.product_batches pb
      WHERE pb.id = NEW.batch_id
        AND pb.company_id = NEW.company_id
        AND pb.product_id = NEW.product_id
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '23503',
        MESSAGE = 'Purchase stock movement batch does not match product/company';
    END IF;
    RETURN NEW;
  END IF;

  v_batch_no := 'PUR-' ||
    COALESCE(NULLIF(v_purchase_number, ''), LEFT(v_purchase_id::text, 8)) ||
    '-' || LEFT(REPLACE(NEW.reference_line_id::text, '-', ''), 8);

  INSERT INTO public.product_batches (
    company_id, product_id, batch_no, expiry_date, is_active
  ) VALUES (
    NEW.company_id, NEW.product_id, v_batch_no, v_expiry_date, true
  )
  ON CONFLICT (company_id, product_id, batch_no)
    WHERE batch_no IS NOT NULL
  DO UPDATE SET
    expiry_date = COALESCE(public.product_batches.expiry_date, EXCLUDED.expiry_date),
    is_active = true
  RETURNING id INTO NEW.batch_id;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.allocate_stock_movement_batches_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_direction text;
  v_batch record;
  v_available numeric;
  v_batch_cost numeric;
  v_remaining numeric;
  v_allocated numeric;
  v_tracked_quantity numeric := 0;
  v_tracked_cost numeric := 0;
BEGIN
  SELECT d.direction
    INTO v_direction
  FROM public.movement_type_direction d
  WHERE d.type = NEW.type;

  IF v_direction IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format('Unknown stock movement type for batch allocation: %s', NEW.type);
  END IF;

  -- Serialize allocation decisions with the same warehouse/product lock used
  -- by the stock-balance trigger. This prevents concurrent sales consuming one batch twice.
  INSERT INTO public.product_stock(company_id, product_id, warehouse_id, quantity, updated_at)
  VALUES (NEW.company_id, NEW.product_id, NEW.warehouse_id, 0, now())
  ON CONFLICT (company_id, product_id, warehouse_id) DO NOTHING;

  PERFORM 1
  FROM public.product_stock ps
  WHERE ps.company_id = NEW.company_id
    AND ps.product_id = NEW.product_id
    AND ps.warehouse_id = NEW.warehouse_id
  FOR UPDATE;

  IF v_direction = 'in' THEN
    INSERT INTO public.stock_movement_batch_allocations (
      stock_movement_id, company_id, product_id, warehouse_id, batch_id,
      direction, quantity, unit_cost, allocation_method
    ) VALUES (
      NEW.id, NEW.company_id, NEW.product_id, NEW.warehouse_id, NEW.batch_id,
      'in', NEW.quantity, GREATEST(COALESCE(NEW.unit_cost, 0), 0),
      CASE WHEN NEW.batch_id IS NULL THEN 'legacy_untracked' ELSE 'receipt' END
    );
    RETURN NEW;
  END IF;

  v_remaining := NEW.quantity;

  -- FEFO first for batches with expiry dates; FIFO by receipt chronology for
  -- batches without expiry metadata. Unknown historical stock is not fabricated
  -- into batches and remains explicitly represented as legacy_untracked.
  FOR v_batch IN
    SELECT pb.id, pb.expiry_date, pb.created_at
    FROM public.product_batches pb
    WHERE pb.company_id = NEW.company_id
      AND pb.product_id = NEW.product_id
      AND pb.is_active = true
    ORDER BY
      pb.expiry_date ASC NULLS LAST,
      pb.created_at ASC NULLS LAST,
      pb.id
    FOR UPDATE
  LOOP
    EXIT WHEN v_remaining <= 0;

    SELECT
      COALESCE(SUM(
        CASE WHEN a.direction = 'in' THEN a.quantity ELSE -a.quantity END
      ), 0),
      CASE
        WHEN COALESCE(SUM(
          CASE WHEN a.direction = 'in' THEN a.quantity ELSE -a.quantity END
        ), 0) > 0
        THEN GREATEST(COALESCE(SUM(
          CASE WHEN a.direction = 'in'
            THEN a.quantity * a.unit_cost
            ELSE -a.quantity * a.unit_cost
          END
        ), 0) / NULLIF(SUM(
          CASE WHEN a.direction = 'in' THEN a.quantity ELSE -a.quantity END
        ), 0), 0)
        ELSE 0
      END
    INTO v_available, v_batch_cost
    FROM public.stock_movement_batch_allocations a
    WHERE a.company_id = NEW.company_id
      AND a.product_id = NEW.product_id
      AND a.warehouse_id = NEW.warehouse_id
      AND a.batch_id = v_batch.id;

    IF v_available <= 0 THEN
      CONTINUE;
    END IF;

    v_allocated := LEAST(v_remaining, v_available);

    INSERT INTO public.stock_movement_batch_allocations (
      stock_movement_id, company_id, product_id, warehouse_id, batch_id,
      direction, quantity, unit_cost, allocation_method
    ) VALUES (
      NEW.id, NEW.company_id, NEW.product_id, NEW.warehouse_id, v_batch.id,
      'out', v_allocated, v_batch_cost,
      CASE WHEN v_batch.expiry_date IS NULL THEN 'fifo' ELSE 'fefo' END
    );

    v_remaining := v_remaining - v_allocated;
    v_tracked_quantity := v_tracked_quantity + v_allocated;
    v_tracked_cost := v_tracked_cost + (v_allocated * v_batch_cost);
  END LOOP;

  IF v_remaining > 0 THEN
    INSERT INTO public.stock_movement_batch_allocations (
      stock_movement_id, company_id, product_id, warehouse_id, batch_id,
      direction, quantity, unit_cost, allocation_method
    ) VALUES (
      NEW.id, NEW.company_id, NEW.product_id, NEW.warehouse_id, NULL,
      'out', v_remaining, GREATEST(COALESCE(NEW.unit_cost, 0), 0),
      'legacy_untracked'
    );
  END IF;

  -- When the entire issue is covered by traceable batches, use the actual
  -- allocated batch cost for the movement/COGS source. For a mixed issue,
  -- preserve the existing warehouse valuation for the untracked legacy part.
  IF v_remaining = 0 AND v_tracked_quantity = NEW.quantity
     AND v_tracked_quantity > 0 THEN
    NEW.unit_cost := round(v_tracked_cost / v_tracked_quantity, 6);
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS b_stock_movement_batch_allocate ON public.stock_movements;
CREATE TRIGGER b_stock_movement_batch_allocate
BEFORE INSERT ON public.stock_movements
FOR EACH ROW
EXECUTE FUNCTION public.allocate_stock_movement_batches_v1();

REVOKE ALL ON FUNCTION public.allocate_stock_movement_batches_v1() FROM PUBLIC, anon, authenticated;
COMMENT ON TABLE public.stock_movement_batch_allocations IS
  'Immutable FIFO/FEFO allocations for stock movements. Null batch_id explicitly means legacy untracked stock; no historical batches are fabricated.';
COMMENT ON FUNCTION public.allocate_stock_movement_batches_v1() IS
  'Serializes product/warehouse issues, allocates known batches FEFO then FIFO, and preserves untracked historical quantities without inventing batches.';
