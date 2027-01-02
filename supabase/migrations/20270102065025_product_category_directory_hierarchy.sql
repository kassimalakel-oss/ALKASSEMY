BEGIN;
CREATE TABLE IF NOT EXISTS public.product_categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  parent_id uuid NULL,
  name text NOT NULL,
  normalized_name text GENERATED ALWAYS AS (lower(regexp_replace(btrim(name), '\\s+', ' ', 'g'))) STORED,
  description text NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT product_categories_name_nonempty CHECK (length(btrim(name)) > 0),
  CONSTRAINT product_categories_id_company_unique UNIQUE (id, company_id),
  CONSTRAINT product_categories_parent_company_fk
    FOREIGN KEY (parent_id, company_id)
    REFERENCES public.product_categories(id, company_id)
    ON DELETE RESTRICT
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_root_name
  ON public.product_categories(company_id, normalized_name) WHERE parent_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_child_name
  ON public.product_categories(company_id, parent_id, normalized_name) WHERE parent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS ix_product_categories_company_parent
  ON public.product_categories(company_id, parent_id, is_active);
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS category_id uuid NULL;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='products_category_company_fk') THEN
    ALTER TABLE public.products ADD CONSTRAINT products_category_company_fk
      FOREIGN KEY (category_id, company_id)
      REFERENCES public.product_categories(id, company_id)
      ON DELETE RESTRICT;
  END IF;
END $$;
ALTER TABLE public.product_categories ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS product_categories_select_company ON public.product_categories;
CREATE POLICY product_categories_select_company ON public.product_categories
  FOR SELECT TO authenticated
  USING (company_id IN (SELECT up.company_id FROM public.user_profiles up WHERE up.id=auth.uid() AND up.is_active IS DISTINCT FROM false));
DROP POLICY IF EXISTS product_categories_insert_company ON public.product_categories;
CREATE POLICY product_categories_insert_company ON public.product_categories
  FOR INSERT TO authenticated
  WITH CHECK (company_id IN (SELECT up.company_id FROM public.user_profiles up WHERE up.id=auth.uid() AND up.is_active IS DISTINCT FROM false));
DROP POLICY IF EXISTS product_categories_update_company ON public.product_categories;
CREATE POLICY product_categories_update_company ON public.product_categories
  FOR UPDATE TO authenticated
  USING (company_id IN (SELECT up.company_id FROM public.user_profiles up WHERE up.id=auth.uid() AND up.is_active IS DISTINCT FROM false))
  WITH CHECK (company_id IN (SELECT up.company_id FROM public.user_profiles up WHERE up.id=auth.uid() AND up.is_active IS DISTINCT FROM false));
DROP POLICY IF EXISTS product_categories_delete_company ON public.product_categories;
CREATE POLICY product_categories_delete_company ON public.product_categories
  FOR DELETE TO authenticated
  USING (company_id IN (SELECT up.company_id FROM public.user_profiles up WHERE up.id=auth.uid() AND up.is_active IS DISTINCT FROM false));
COMMIT;