CREATE OR REPLACE FUNCTION public.create_product_with_opening_stocks_v2(
  p_product jsonb,
  p_openings jsonb DEFAULT '[]'::jsonb,
  p_batch jsonb DEFAULT NULL::jsonb,
  p_user_id uuid DEFAULT NULL::uuid
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_result jsonb;
  v_product_id uuid;
  v_company_id uuid;
  v_category_id uuid;
  v_category_name text;
  v_product public.products%ROWTYPE;
BEGIN
  v_result := public.create_product_with_opening_stocks_v1(
    p_product, p_openings, p_batch, p_user_id
  );
  v_product_id := NULLIF(v_result->>'id','')::uuid;
  v_company_id := NULLIF(p_product->>'company_id','')::uuid;
  v_category_id := NULLIF(p_product->>'category_id','')::uuid;

  IF v_category_id IS NOT NULL THEN
    SELECT name INTO v_category_name
    FROM public.product_categories
    WHERE id = v_category_id AND company_id = v_company_id AND is_active = true;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='23503',
        MESSAGE='مجموعة الأصناف المحددة غير موجودة أو لا تتبع الشركة';
    END IF;
  ELSE
    v_category_name := NULLIF(btrim(p_product->>'category'),'');
  END IF;

  UPDATE public.products
  SET category_id = v_category_id,
      category = COALESCE(v_category_name, category),
      updated_at = now()
  WHERE id = v_product_id AND company_id = v_company_id
  RETURNING * INTO v_product;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='تعذر ربط مجموعة الصنف';
  END IF;
  RETURN to_jsonb(v_product);
END;
$function$;
REVOKE ALL ON FUNCTION public.create_product_with_opening_stocks_v2(jsonb,jsonb,jsonb,uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_product_with_opening_stocks_v2(jsonb,jsonb,jsonb,uuid)
  TO authenticated;