-- POS returns must retain the exact retail unit snapshot of the source sale line.
BEGIN;

ALTER TABLE public.pos_return_items
  ADD COLUMN IF NOT EXISTS selected_unit_id uuid,
  ADD COLUMN IF NOT EXISTS selected_unit_name text,
  ADD COLUMN IF NOT EXISTS selected_quantity numeric,
  ADD COLUMN IF NOT EXISTS unit_factor_to_base numeric;

CREATE OR REPLACE FUNCTION public.create_pos_return_full_v1_core(p_original_transaction_id uuid, p_session_id uuid, p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid, p_user_id uuid, p_return_number text, p_items jsonb, p_reason text, p_period_id uuid, p_currency text, p_exchange_rate numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
AS $function$
DECLARE s record; original public.pos_transactions%rowtype; existing public.pos_returns%rowtype;
 item jsonb; qty numeric; price numeric; discount numeric; tax numeric; total numeric:=0;
 product_id uuid; uom record;
 discount_total numeric:=0; tax_total numeric:=0; cost numeric; return_id uuid; request_hash text;
BEGIN
 IF auth.uid() IS NOT NULL AND auth.uid()<>p_user_id THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='مستخدم المرتجع غير مطابق للجلسة'; END IF;
 IF p_original_transaction_id IS NULL OR p_session_id IS NULL OR p_company_id IS NULL OR p_warehouse_id IS NULL
 OR p_user_id IS NULL OR p_return_number IS NULL OR btrim(p_return_number)='' OR jsonb_typeof(p_items)<>'array'
 OR jsonb_array_length(p_items)=0 OR p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات مرتجع نقاط البيع غير صالحة';
 END IF;
 SELECT * INTO s FROM public.pos_sessions WHERE id=p_session_id FOR UPDATE;
 IF NOT FOUND OR s.status<>'open' OR s.company_id<>p_company_id OR s.warehouse_id<>p_warehouse_id OR s.cashier_id<>p_user_id THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='جلسة نقاط البيع غير صالحة للمرتجع';
 END IF;
 SELECT * INTO original FROM public.pos_transactions WHERE id=p_original_transaction_id AND company_id=p_company_id FOR UPDATE;
 IF NOT FOUND OR original.status<>'completed' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='عملية البيع الأصلية غير مكتملة'; END IF;
 request_hash:=md5(jsonb_build_object('original',p_original_transaction_id,'items',p_items,'warehouse',p_warehouse_id,'reason',p_reason,'currency',p_currency,'rate',p_exchange_rate)::text);
 SELECT * INTO existing FROM public.pos_returns WHERE return_number=p_return_number;
 IF FOUND THEN
  IF existing.request_hash IS DISTINCT FROM request_hash THEN RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='رقم المرتجع مستخدم لبيانات مختلفة'; END IF;
  RETURN jsonb_build_object('success',true,'duplicate',true,'return_id',existing.id,'return_number',existing.return_number,'total_amount',existing.total_amount,'discount_amount',existing.discount_amount,'tax_amount',existing.tax_amount);
 END IF;
 INSERT INTO public.pos_returns(original_transaction_id,session_id,company_id,branch_id,warehouse_id,user_id,return_number,total_amount,discount_amount,tax_amount,
 reason,status,is_posted,created_by,created_at,period_id,exchange_rate,currency_code,request_hash)
 VALUES(p_original_transaction_id,p_session_id,p_company_id,p_branch_id,p_warehouse_id,p_user_id,p_return_number,0,0,0,
 NULLIF(p_reason,''),'completed',false,p_user_id,now(),p_period_id,p_exchange_rate,p_currency,request_hash)
 RETURNING id INTO return_id;
 FOR item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
  qty:=COALESCE(NULLIF(item->>'quantity','')::numeric,0); price:=COALESCE(NULLIF(item->>'unit_price','')::numeric,0);
  discount:=COALESCE(NULLIF(item->>'discount_amount','')::numeric,0); tax:=COALESCE(NULLIF(item->>'tax_amount','')::numeric,0);
  cost:=COALESCE(NULLIF(item->>'cost_per_unit_base','')::numeric,NULLIF(item->>'cost_per_unit','')::numeric,0);
  IF NULLIF(item->>'source_item_id','') IS NULL OR qty<=0 OR price<0 OR discount<0 OR tax<0 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='كل سطر مرتجع يجب ربطه بسطر البيع الأصلي';
  END IF;
  total:=total+(qty*price-discount+tax); discount_total:=discount_total+discount; tax_total:=tax_total+tax;
  product_id := (item->>'product_id')::uuid;
  SELECT * INTO uom
  FROM public.resolve_product_uom_snapshot(p_company_id,product_id,qty,item);
  INSERT INTO public.pos_return_items(
   return_id,product_id,product_name,quantity,unit_price,cost_per_unit,total,
   exchange_rate,created_at,source_item_id,cost_per_unit_base,discount_amount,tax_amount,
   selected_unit_id,selected_unit_name,selected_quantity,unit_factor_to_base)
  VALUES(return_id,product_id,COALESCE(NULLIF(item->>'product_name',''),'صنف'),qty,price,cost,
   qty*price-discount+tax,p_exchange_rate,now(),(item->>'source_item_id')::uuid,cost,discount,tax,
   uom.selected_unit_id,uom.selected_unit_name,uom.selected_quantity,uom.unit_factor_to_base);
 END LOOP;
 UPDATE public.pos_returns SET total_amount=round(total,2),discount_amount=round(discount_total,2),tax_amount=round(tax_total,2) WHERE id=return_id;
 RETURN jsonb_build_object('success',true,'duplicate',false,'return_id',return_id,'return_number',p_return_number,'total_amount',round(total,2),'discount_amount',round(discount_total,2),'tax_amount',round(tax_total,2));
END; $function$;

COMMIT;
