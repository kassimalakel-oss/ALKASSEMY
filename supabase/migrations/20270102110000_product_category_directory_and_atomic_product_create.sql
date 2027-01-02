BEGIN;
CREATE TABLE IF NOT EXISTS public.product_categories (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
 parent_id uuid NULL, name text NOT NULL,
 normalized_name text GENERATED ALWAYS AS (lower(regexp_replace(btrim(name), '\\s+', ' ', 'g'))) STORED,
 description text NULL, is_active boolean NOT NULL DEFAULT true,
 created_at timestamptz NOT NULL DEFAULT now(), updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT product_categories_name_nonempty CHECK(length(btrim(name))>0),
 CONSTRAINT product_categories_id_company_unique UNIQUE(id,company_id),
 CONSTRAINT product_categories_parent_company_fk FOREIGN KEY(parent_id,company_id)
 REFERENCES public.product_categories(id,company_id) ON DELETE RESTRICT
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_root_name ON public.product_categories(company_id,normalized_name) WHERE parent_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_product_categories_child_name ON public.product_categories(company_id,parent_id,normalized_name) WHERE parent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS ix_product_categories_company_parent ON public.product_categories(company_id,parent_id,is_active);
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS category_id uuid NULL;
DO $$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conname='products_category_company_fk') THEN
 ALTER TABLE public.products ADD CONSTRAINT products_category_company_fk FOREIGN KEY(category_id,company_id)
 REFERENCES public.product_categories(id,company_id) ON DELETE RESTRICT; END IF; END $$;
ALTER TABLE public.product_categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY product_categories_select_company ON public.product_categories FOR SELECT TO authenticated USING(company_id IN(SELECT company_id FROM public.user_profiles WHERE id=auth.uid() AND is_active IS DISTINCT FROM false));
CREATE POLICY product_categories_insert_company ON public.product_categories FOR INSERT TO authenticated WITH CHECK(company_id IN(SELECT company_id FROM public.user_profiles WHERE id=auth.uid() AND is_active IS DISTINCT FROM false));
CREATE POLICY product_categories_update_company ON public.product_categories FOR UPDATE TO authenticated USING(company_id IN(SELECT company_id FROM public.user_profiles WHERE id=auth.uid() AND is_active IS DISTINCT FROM false)) WITH CHECK(company_id IN(SELECT company_id FROM public.user_profiles WHERE id=auth.uid() AND is_active IS DISTINCT FROM false));
CREATE POLICY product_categories_delete_company ON public.product_categories FOR DELETE TO authenticated USING(company_id IN(SELECT company_id FROM public.user_profiles WHERE id=auth.uid() AND is_active IS DISTINCT FROM false));
COMMIT;
CREATE OR REPLACE FUNCTION public.create_product_with_opening_stocks_v2(p_product jsonb,p_openings jsonb DEFAULT '[]'::jsonb,p_batch jsonb DEFAULT NULL::jsonb,p_user_id uuid DEFAULT NULL::uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'public','pg_temp' AS $function$
DECLARE v_result jsonb; v_product_id uuid; v_company_id uuid; v_category_id uuid; v_category_name text; v_product public.products%ROWTYPE;
BEGIN
 v_result:=public.create_product_with_opening_stocks_v1(p_product,p_openings,p_batch,p_user_id);
 v_product_id:=NULLIF(v_result->>'id','')::uuid; v_company_id:=NULLIF(p_product->>'company_id','')::uuid; v_category_id:=NULLIF(p_product->>'category_id','')::uuid;
 IF v_category_id IS NOT NULL THEN
  SELECT name INTO v_category_name FROM public.product_categories WHERE id=v_category_id AND company_id=v_company_id AND is_active=true;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='مجموعة الأصناف المحددة غير موجودة أو لا تتبع الشركة'; END IF;
 ELSE v_category_name:=NULLIF(btrim(p_product->>'category'),''); END IF;
 UPDATE public.products SET category_id=v_category_id,category=COALESCE(v_category_name,category),updated_at=now()
 WHERE id=v_product_id AND company_id=v_company_id RETURNING * INTO v_product;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='تعذر ربط مجموعة الصنف'; END IF;
 RETURN to_jsonb(v_product);
END; $function$;
REVOKE ALL ON FUNCTION public.create_product_with_opening_stocks_v2(jsonb,jsonb,jsonb,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_product_with_opening_stocks_v2(jsonb,jsonb,jsonb,uuid) TO authenticated;
