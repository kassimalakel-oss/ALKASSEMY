-- Flutter return schema compatibility and relational integrity.
-- Does not alter RLS, policies, grants, or production data.
BEGIN;

ALTER TABLE public.purchase_returns
  ADD COLUMN IF NOT EXISTS return_date date,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS generic_return_id uuid REFERENCES public.returns(id) ON DELETE SET NULL;

ALTER TABLE public.sales_returns
  ADD COLUMN IF NOT EXISTS return_date date,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS generic_return_id uuid REFERENCES public.returns(id) ON DELETE SET NULL;

-- Resolve legacy party IDs through the explicit parties -> suppliers/customers links.
-- Never assume a parties.id is also a suppliers.id or customers.id.
UPDATE public.purchase_returns pr
SET supplier_id = p.supplier_id
FROM public.parties p
WHERE pr.party_id = p.id AND p.company_id = pr.company_id
  AND pr.supplier_id IS NULL AND p.supplier_id IS NOT NULL;

UPDATE public.purchase_returns pr
SET party_id = p.id
FROM public.parties p
WHERE pr.supplier_id = p.supplier_id AND p.company_id = pr.company_id
  AND pr.party_id IS NULL;

UPDATE public.sales_returns sr
SET customer_id = p.customer_id
FROM public.parties p
WHERE sr.party_id = p.id AND p.company_id = sr.company_id
  AND sr.customer_id IS NULL AND p.customer_id IS NOT NULL;

UPDATE public.sales_returns sr
SET party_id = p.id
FROM public.parties p
WHERE sr.customer_id = p.customer_id AND p.company_id = sr.company_id
  AND sr.party_id IS NULL;

UPDATE public.purchase_returns SET return_date = COALESCE(return_date, date);
UPDATE public.sales_returns SET return_date = COALESCE(return_date, date);

CREATE OR REPLACE FUNCTION public.sync_flutter_purchase_return_columns()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_supplier_id uuid;
  v_party_id uuid;
  v_total numeric;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.date := COALESCE(NEW.return_date, NEW.date, CURRENT_DATE);
    NEW.return_date := NEW.date;
    v_total := COALESCE(NULLIF(NEW.total_amount, 0), NEW.total, 0);
  ELSE
    IF NEW.return_date IS DISTINCT FROM OLD.return_date THEN
      NEW.date := NEW.return_date;
    ELSIF NEW.date IS DISTINCT FROM OLD.date THEN
      NEW.return_date := NEW.date;
    END IF;
    IF NEW.total_amount IS DISTINCT FROM OLD.total_amount THEN
      v_total := NEW.total_amount;
    ELSIF NEW.total IS DISTINCT FROM OLD.total THEN
      v_total := NEW.total;
    ELSE
      v_total := COALESCE(NEW.total_amount, NEW.total, 0);
    END IF;
  END IF;

  IF NEW.party_id IS NOT NULL THEN
    SELECT p.supplier_id INTO v_supplier_id
    FROM public.parties p
    WHERE p.id = NEW.party_id AND p.company_id = NEW.company_id
      AND (p.party_type = 'supplier' OR 'supplier' = ANY(COALESCE(p.roles, ARRAY[]::text[])));
    IF v_supplier_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'party_id لا يرتبط بمورد صالح في جدول parties';
    END IF;
    IF NEW.supplier_id IS NOT NULL AND NEW.supplier_id IS DISTINCT FROM v_supplier_id THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'supplier_id لا يطابق المورد المرتبط بـ party_id';
    END IF;
    NEW.supplier_id := v_supplier_id;
  ELSIF NEW.supplier_id IS NOT NULL THEN
    SELECT p.id INTO v_party_id
    FROM public.parties p
    WHERE p.supplier_id = NEW.supplier_id AND p.company_id = NEW.company_id
    LIMIT 1;
    NEW.party_id := v_party_id;
  END IF;

  IF NEW.supplier_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23502',
      MESSAGE = 'يجب ربط مرتجع المشتريات بمورد صالح';
  END IF;

  NEW.total_amount := v_total;
  NEW.total := v_total;
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_flutter_sales_return_columns()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_customer_id uuid;
  v_party_id uuid;
  v_total numeric;
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.date := COALESCE(NEW.return_date, NEW.date, CURRENT_DATE);
    NEW.return_date := NEW.date;
    v_total := COALESCE(NULLIF(NEW.total_amount, 0), NEW.total, 0);
  ELSE
    IF NEW.return_date IS DISTINCT FROM OLD.return_date THEN
      NEW.date := NEW.return_date;
    ELSIF NEW.date IS DISTINCT FROM OLD.date THEN
      NEW.return_date := NEW.date;
    END IF;
    IF NEW.total_amount IS DISTINCT FROM OLD.total_amount THEN
      v_total := NEW.total_amount;
    ELSIF NEW.total IS DISTINCT FROM OLD.total THEN
      v_total := NEW.total;
    ELSE
      v_total := COALESCE(NEW.total_amount, NEW.total, 0);
    END IF;
  END IF;

  IF NEW.party_id IS NOT NULL THEN
    SELECT p.customer_id INTO v_customer_id
    FROM public.parties p
    WHERE p.id = NEW.party_id AND p.company_id = NEW.company_id
      AND (p.party_type = 'customer' OR 'customer' = ANY(COALESCE(p.roles, ARRAY[]::text[])));
    IF v_customer_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'party_id لا يرتبط بعميل صالح في جدول parties';
    END IF;
    IF NEW.customer_id IS NOT NULL AND NEW.customer_id IS DISTINCT FROM v_customer_id THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'customer_id لا يطابق العميل المرتبط بـ party_id';
    END IF;
    NEW.customer_id := v_customer_id;
  ELSIF NEW.customer_id IS NOT NULL THEN
    SELECT p.id INTO v_party_id
    FROM public.parties p
    WHERE p.customer_id = NEW.customer_id AND p.company_id = NEW.company_id
    LIMIT 1;
    NEW.party_id := v_party_id;
  END IF;

  IF NEW.customer_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23502',
      MESSAGE = 'يجب ربط مرتجع المبيعات بعميل صالح';
  END IF;

  NEW.total_amount := v_total;
  NEW.total := v_total;
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_flutter_purchase_return_columns ON public.purchase_returns;
CREATE TRIGGER trg_sync_flutter_purchase_return_columns
BEFORE INSERT OR UPDATE ON public.purchase_returns
FOR EACH ROW EXECUTE FUNCTION public.sync_flutter_purchase_return_columns();

DROP TRIGGER IF EXISTS trg_sync_flutter_sales_return_columns ON public.sales_returns;
CREATE TRIGGER trg_sync_flutter_sales_return_columns
BEFORE INSERT OR UPDATE ON public.sales_returns
FOR EACH ROW EXECUTE FUNCTION public.sync_flutter_sales_return_columns();

CREATE TABLE IF NOT EXISTS public.purchase_return_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  return_id uuid NOT NULL REFERENCES public.purchase_returns(id) ON DELETE CASCADE,
  product_id uuid,
  product_name text,
  quantity numeric NOT NULL CHECK (quantity > 0),
  unit_price numeric NOT NULL DEFAULT 0,
  discount_amount numeric NOT NULL DEFAULT 0,
  tax_amount numeric NOT NULL DEFAULT 0,
  total numeric NOT NULL DEFAULT 0,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.sales_return_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  return_id uuid NOT NULL REFERENCES public.sales_returns(id) ON DELETE CASCADE,
  product_id uuid,
  product_name text,
  quantity numeric NOT NULL CHECK (quantity > 0),
  unit_price numeric NOT NULL DEFAULT 0,
  discount_amount numeric NOT NULL DEFAULT 0,
  tax_amount numeric NOT NULL DEFAULT 0,
  total numeric NOT NULL DEFAULT 0,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.purchase_return_items ADD COLUMN IF NOT EXISTS reason text;
ALTER TABLE public.sales_return_items ADD COLUMN IF NOT EXISTS reason text;

CREATE INDEX IF NOT EXISTS idx_purchase_return_items_return_id
  ON public.purchase_return_items(return_id);
CREATE INDEX IF NOT EXISTS idx_sales_return_items_return_id
  ON public.sales_return_items(return_id);
CREATE UNIQUE INDEX IF NOT EXISTS uq_purchase_returns_generic_return
  ON public.purchase_returns(generic_return_id) WHERE generic_return_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_sales_returns_generic_return
  ON public.sales_returns(generic_return_id) WHERE generic_return_id IS NOT NULL;

COMMIT;
