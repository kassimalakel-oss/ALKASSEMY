ALTER TABLE public.product_categories DROP COLUMN normalized_name;
ALTER TABLE public.product_categories
  ADD COLUMN normalized_name text GENERATED ALWAYS AS
    (lower(regexp_replace(btrim(name), '[[:space:]]+', ' ', 'g'))) STORED;
