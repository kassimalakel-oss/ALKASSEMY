BEGIN;

CREATE OR REPLACE FUNCTION public.guard_pos_return_source_item()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_original uuid;
  v_company uuid;
  v_product uuid;
  v_sold_qty numeric;
  v_sold_cost numeric;
  v_sold_txn uuid;
  v_sold_price numeric;
  v_sold_discount numeric;
  v_sold_tax numeric;
  v_returned numeric;
  v_allowed_discount numeric;
  v_allowed_tax numeric;
BEGIN
  SELECT r.original_transaction_id,r.company_id
    INTO v_original,v_company
  FROM public.pos_returns r WHERE r.id=NEW.return_id FOR UPDATE;
  IF v_original IS NULL OR NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='يجب ربط مرتجع نقاط البيع بسطر البيع الأصلي';
  END IF;

  SELECT i.product_id,i.quantity,i.cost_per_unit,i.transaction_id,
         i.unit_price,i.discount_amount,i.tax_amount
    INTO v_product,v_sold_qty,v_sold_cost,v_sold_txn,
         v_sold_price,v_sold_discount,v_sold_tax
  FROM public.pos_transaction_items i
  WHERE i.id=NEW.source_item_id FOR UPDATE;
  IF NOT FOUND OR v_sold_txn IS DISTINCT FROM v_original
     OR v_product IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='سطر مصدر مرتجع نقاط البيع لا يطابق الصنف أو الفاتورة الأصلية';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.pos_transactions t
    WHERE t.id=v_original AND t.company_id=v_company
      AND t.status='completed' AND COALESCE(t.is_posted,false)
      AND NOT COALESCE(t.is_voided,false)
      AND t.journal_entry_id IS NOT NULL
      AND EXISTS (
        SELECT 1 FROM public.journal_entries je
        WHERE je.id=t.journal_entry_id AND je.company_id=v_company
          AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
      )
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إرجاع بيع POS غير مرحّل أو ملغى أو بلا قيد محاسبي صالح';
  END IF;

  SELECT COALESCE(sum(ri.quantity),0) INTO v_returned
  FROM public.pos_return_items ri
  JOIN public.pos_returns r ON r.id=ri.return_id
  WHERE ri.source_item_id=NEW.source_item_id
    AND r.id<>NEW.return_id
    AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided');

  IF NEW.quantity IS NULL OR NEW.quantity<=0
     OR v_sold_qty IS NULL OR v_sold_qty<=0
     OR v_returned+NEW.quantity>v_sold_qty+0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='كمية مرتجع نقاط البيع تتجاوز الكمية المباعة المتبقية';
  END IF;

  IF NEW.unit_price IS NULL OR abs(NEW.unit_price-v_sold_price)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='سعر مرتجع POS يجب أن يطابق سعر سطر البيع الأصلي';
  END IF;

  v_allowed_discount:=round(COALESCE(v_sold_discount,0)*NEW.quantity/v_sold_qty,2);
  v_allowed_tax:=round(COALESCE(v_sold_tax,0)*NEW.quantity/v_sold_qty,2);
  IF COALESCE(NEW.discount_amount,0)<0
     OR COALESCE(NEW.tax_amount,0)<0
     OR COALESCE(NEW.discount_amount,0)>v_allowed_discount+0.02
     OR COALESCE(NEW.tax_amount,0)>v_allowed_tax+0.02 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='خصم أو ضريبة مرتجع POS يتجاوزان الحصة النسبية لسطر البيع الأصلي';
  END IF;

  NEW.cost_per_unit:=COALESCE(v_sold_cost,0);
  NEW.cost_per_unit_base:=COALESCE(v_sold_cost,0);
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.guard_pos_return_source_item() FROM PUBLIC,anon,authenticated;

COMMIT;
