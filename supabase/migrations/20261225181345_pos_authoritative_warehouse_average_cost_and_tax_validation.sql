-- POS COGS uses the persisted warehouse moving-average snapshot.
-- Reject unresolved historical cost positions instead of silently posting zero COGS.
CREATE OR REPLACE FUNCTION public.create_pos_transaction_full_v2(p_session_id uuid, p_company_id uuid, p_branch_id uuid, p_warehouse_id uuid, p_user_id uuid, p_transaction_number text, p_items jsonb, p_payment_method text, p_discount_percent numeric, p_tax_rate numeric, p_customer_id uuid, p_customer_name text, p_period_id uuid, p_currency text, p_exchange_rate numeric, p_cash_box_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE s record; existing public.pos_transactions%rowtype; item jsonb; product_id uuid;
 qty numeric; price numeric; cost numeric; discount numeric; tax numeric;
 subtotal numeric:=0; item_discount numeric:=0; header_discount numeric:=0;
 tax_total numeric:=0; total numeric:=0; total_cost numeric:=0;
 txn_id uuid; txn_number text; line_total numeric; request_hash text; line_tax_base numeric:=0; tax_ratio numeric:=0; line_header_discount numeric:=0; item_tax_rate numeric:=0;
BEGIN
 IF auth.uid() IS NOT NULL AND auth.uid()<>p_user_id THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='مستخدم نقاط البيع غير مطابق للجلسة'; END IF;
 IF p_session_id IS NULL OR p_company_id IS NULL OR p_user_id IS NULL OR p_warehouse_id IS NULL
 OR p_transaction_number IS NULL OR btrim(p_transaction_number)='' OR jsonb_typeof(p_items)<>'array'
 OR jsonb_array_length(p_items)=0 OR p_exchange_rate IS NULL OR p_exchange_rate<=0
 OR p_discount_percent<0 OR p_discount_percent>100 OR p_tax_rate<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='بيانات معاملة نقاط البيع غير صالحة';
 END IF;
 IF p_payment_method NOT IN ('cash','bank','card','transfer','wallet') THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='طريقة دفع نقاط البيع غير مدعومة';
 END IF;
 SELECT * INTO s FROM public.pos_sessions WHERE id=p_session_id FOR UPDATE;
 IF NOT FOUND OR s.status<>'open' OR s.company_id<>p_company_id OR s.warehouse_id<>p_warehouse_id
 OR s.cashier_id<>p_user_id OR (s.branch_id IS NOT NULL AND s.branch_id<>p_branch_id) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='جلسة نقاط البيع غير مفتوحة أو لا تطابق الشركة والمخزن والمستخدم';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.warehouses w WHERE w.id=p_warehouse_id AND w.company_id=p_company_id AND w.is_active IS DISTINCT FROM false) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='المخزن غير تابع للشركة أو غير نشط';
 END IF;
 request_hash:=md5(jsonb_build_object('session',p_session_id,'branch',p_branch_id,'warehouse',p_warehouse_id,'items',p_items,
 'payment',p_payment_method,'discount',p_discount_percent,'tax',p_tax_rate,'customer',p_customer_id,'currency',p_currency,'rate',p_exchange_rate)::text);
 SELECT * INTO existing FROM public.pos_transactions WHERE company_id=p_company_id AND transaction_number=p_transaction_number;
 IF FOUND THEN
  IF existing.request_hash IS DISTINCT FROM request_hash THEN RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='رقم المعاملة مستخدم لبيانات مختلفة'; END IF;
  RETURN jsonb_build_object('success',true,'duplicate',true,'transaction_id',existing.id,'transaction_number',existing.transaction_number,'subtotal',existing.subtotal,'discount_amount',existing.discount_amount,'tax_amount',existing.tax_amount,'total_amount',existing.total_amount,'total_cost',existing.total_cost);
 END IF;
 FOR item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
  qty:=COALESCE(NULLIF(item->>'quantity','')::numeric,0);
  price:=COALESCE(NULLIF(item->>'unit_price','')::numeric,0);
  discount:=COALESCE(NULLIF(item->>'discount_amount','')::numeric,qty*price*COALESCE(NULLIF(item->>'discount_percent','')::numeric,0)/100);
  item_tax_rate:=COALESCE(NULLIF(item->>'tax_rate','')::numeric,0);
  IF item_tax_rate<=0 THEN item_tax_rate:=COALESCE(p_tax_rate,0); END IF;
  product_id:=NULLIF(item->>'product_id','')::uuid;
  IF product_id IS NULL OR qty<=0 OR price<0 OR discount<0 OR discount>qty*price OR item_tax_rate<0 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='سطر نقاط البيع يحتوي كمية أو سعرًا أو خصمًا أو ضريبة غير صالحة';
  END IF;
  IF NOT EXISTS(SELECT 1 FROM public.products p WHERE p.id=product_id AND p.company_id=p_company_id AND p.is_active IS DISTINCT FROM false) THEN
   RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='الصنف غير تابع للشركة أو غير نشط';
  END IF;
  cost:=public.get_product_warehouse_average_cost(p_company_id,product_id,p_warehouse_id);
  IF cost IS NULL OR cost<0 THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا يمكن إتمام البيع: متوسط تكلفة الصنف في المخزن غير موثوق أو غير متاح';
  END IF;
  tax:=(qty*price-discount)*(item_tax_rate/100);
  subtotal:=subtotal+qty*price; item_discount:=item_discount+discount;
  line_tax_base:=line_tax_base+(qty*price-discount)*(item_tax_rate/100); total_cost:=total_cost+qty*cost;
 END LOOP;
 header_discount:=round((subtotal-item_discount)*p_discount_percent/100,2);
 tax_ratio:=CASE WHEN subtotal-item_discount>0 THEN (subtotal-item_discount-header_discount)/(subtotal-item_discount) ELSE 0 END;
 tax_total:=round(line_tax_base*tax_ratio,2);
 total:=round(subtotal-item_discount-header_discount+tax_total,2);
 INSERT INTO public.pos_transactions(session_id,company_id,customer_id,transaction_number,subtotal,discount_percent,discount_amount,
 tax_rate,tax_amount,total_amount,payment_method,payment_status,items_count,created_by,created_at,warehouse_id,customer_name,
 user_id,total_cost,status,branch_id,is_posted,period_id,currency_code,exchange_rate,original_subtotal,original_tax_amount,
 original_discount_amount,original_total_amount,original_currency_code,base_currency_subtotal,base_currency_tax_amount,base_currency_discount_amount,base_currency_total_amount,base_currency_total_cost,cash_box_id,currency,request_hash)
 VALUES(p_session_id,p_company_id,p_customer_id,p_transaction_number,subtotal,p_discount_percent,item_discount+header_discount,
 p_tax_rate,tax_total,total,p_payment_method,'paid',jsonb_array_length(p_items),p_user_id,now(),p_warehouse_id,p_customer_name,
 p_user_id,round(total_cost,2),'completed',p_branch_id,false,p_period_id,p_currency,p_exchange_rate,subtotal,tax_total,
 item_discount+header_discount,total,p_currency,round(subtotal/p_exchange_rate,2),round(tax_total/p_exchange_rate,2),round((item_discount+header_discount)/p_exchange_rate,2),round(total/p_exchange_rate,2),round(total_cost,2),p_cash_box_id,p_currency,request_hash)
 RETURNING id,transaction_number INTO txn_id,txn_number;
 FOR item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
  qty:=(item->>'quantity')::numeric; price:=COALESCE(NULLIF(item->>'unit_price','')::numeric,0);
  discount:=COALESCE(NULLIF(item->>'discount_amount','')::numeric,qty*price*COALESCE(NULLIF(item->>'discount_percent','')::numeric,0)/100);
  item_tax_rate:=COALESCE(NULLIF(item->>'tax_rate','')::numeric,0);
  IF item_tax_rate<=0 THEN item_tax_rate:=COALESCE(p_tax_rate,0); END IF;
  cost:=public.get_product_warehouse_average_cost(p_company_id,(item->>'product_id')::uuid,p_warehouse_id);
  IF cost IS NULL OR cost<0 THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='تعذر تثبيت تكلفة سطر POS من متوسط تكلفة المخزن';
  END IF;
  line_header_discount:=CASE WHEN subtotal-item_discount>0 THEN (qty*price-discount)*header_discount/(subtotal-item_discount) ELSE 0 END;
  tax:=(qty*price-discount-line_header_discount)*(item_tax_rate/100);
  line_total:=qty*price-discount-line_header_discount+tax;
  INSERT INTO public.pos_transaction_items(transaction_id,product_id,product_name,barcode,quantity,unit_price,cost_per_unit,
   discount_percent,discount_amount,tax_rate,tax_amount,total,created_at,currency,exchange_rate)
  VALUES(txn_id,(item->>'product_id')::uuid,NULLIF(item->>'product_name',''),NULLIF(item->>'barcode',''),qty,price,cost,
   COALESCE(NULLIF(item->>'discount_percent','')::numeric,0),discount,item_tax_rate,
   tax,line_total,now(),p_currency,p_exchange_rate);
 END LOOP;
 UPDATE public.pos_sessions SET total_sales=COALESCE(total_sales,0)+total,total_transactions=COALESCE(total_transactions,0)+1,
 total_cash=CASE WHEN p_payment_method='cash' THEN COALESCE(total_cash,0)+total ELSE total_cash END,
 total_card=CASE WHEN p_payment_method='card' THEN COALESCE(total_card,0)+total ELSE total_card END,
 total_transfer=CASE WHEN p_payment_method IN ('transfer','bank') THEN COALESCE(total_transfer,0)+total ELSE total_transfer END,
 total_wallet=CASE WHEN p_payment_method='wallet' THEN COALESCE(total_wallet,0)+total ELSE total_wallet END
 WHERE id=p_session_id;
 RETURN jsonb_build_object('success',true,'duplicate',false,'transaction_id',txn_id,'transaction_number',txn_number,'subtotal',subtotal,'discount_amount',item_discount+header_discount,'tax_amount',tax_total,'total_amount',total,'total_cost',round(total_cost,2));
END; $function$
