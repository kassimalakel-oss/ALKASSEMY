CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_root_name
  ON public.product_categories(company_id, normalized_name)
  WHERE parent_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_child_name
  ON public.product_categories(company_id, parent_id, normalized_name)
  WHERE parent_id IS NOT NULL;
