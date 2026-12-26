-- Move POS financial posting into the same PostgreSQL transaction as the sale and stock movements.
ALTER TABLE public.pos_transactions
  ADD COLUMN IF NOT EXISTS is_voided boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS void_reason text,
  ADD COLUMN IF NOT EXISTS voided_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS voided_at timestamptz;

-- The previous client-side AccountingService call could fail after the sale and stock had committed.

ALTER FUNCTION public.create_pos_transaction_full_v2(
  uuid, uuid, uuid, uuid, uuid, text, jsonb, text, numeric, numeric,
  uuid, text, uuid, text, numeric, uuid
) RENAME TO create_pos_transaction_full_v2_core;

REVOKE ALL ON FUNCTION public.create_pos_transaction_full_v2_core(
  uuid, uuid, uuid, uuid, uuid, text, jsonb, text, numeric, numeric,
  uuid, text, uuid, text, numeric, uuid
) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_pos_transaction_full_v2(
  p_session_id uuid,
  p_company_id uuid,
  p_branch_id uuid,
  p_warehouse_id uuid,
  p_user_id uuid,
  p_transaction_number text,
  p_items jsonb,
  p_payment_method text,
  p_discount_percent numeric,
  p_tax_rate numeric,
  p_customer_id uuid,
  p_customer_name text,
  p_period_id uuid,
  p_currency text,
  p_exchange_rate numeric,
  p_cash_box_id uuid
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_result jsonb;
  v_txn_id uuid;
  v_txn public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
  v_base_currency text;
  v_receivable_account uuid;
  v_sales_account uuid;
  v_discount_account uuid;
  v_tax_account uuid;
  v_inventory_account uuid;
  v_cogs_account uuid;
  v_payment_account uuid;
  v_cash_box_account uuid;
  v_effective_cash_box uuid;
  v_base_total numeric;
  v_base_tax numeric;
  v_base_discount numeric;
  v_base_cost numeric;
  v_base_net_sales numeric;
  v_details jsonb := '[]'::jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
BEGIN
  -- Sale rows, item rows, stock movements and session totals are created by the
  -- original validated core. Any later exception here rolls all of them back.
  v_result := public.create_pos_transaction_full_v2_core(
    p_session_id,p_company_id,p_branch_id,p_warehouse_id,p_user_id,
    p_transaction_number,p_items,p_payment_method,p_discount_percent,p_tax_rate,
    p_customer_id,p_customer_name,p_period_id,p_currency,p_exchange_rate,p_cash_box_id
  );

  IF COALESCE((v_result->>'success')::boolean,false)=false
     OR NULLIF(v_result->>'transaction_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='تعذر إنشاء معاملة نقاط البيع داخل المسار الموحد';
  END IF;
  v_txn_id := (v_result->>'transaction_id')::uuid;

  SELECT * INTO v_txn
  FROM public.pos_transactions
  WHERE id=v_txn_id AND company_id=p_company_id
  FOR UPDATE;
  IF NOT FOUND OR v_txn.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_txn.is_voided,false)
     OR v_txn.session_id IS DISTINCT FROM p_session_id
     OR v_txn.branch_id IS DISTINCT FROM p_branch_id
     OR v_txn.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='معاملة نقاط البيع غير موجودة أو غير مكتملة أو ملغاة';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_txn.session_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND
     OR (v_session.status IS DISTINCT FROM 'open' AND COALESCE(v_txn.is_posted,false)=false)
     OR v_session.branch_id IS DISTINCT FROM p_branch_id
     OR v_session.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة نقاط البيع لا تطابق الشركة أو الفرع أو المخزن أو أنها مغلقة';
  END IF;

  -- Never auto-post an old transaction unless every sale line has exactly
  -- one matching stock issue. This prevents the new wrapper becoming a
  -- bypass around historical inventory reconciliation.
  IF EXISTS (
    SELECT 1 FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=p_company_id
          AND sm.reference_type='pos_transaction'
          AND sm.reference_id=v_txn.id
          AND sm.reference_line_id=i.id
          AND sm.product_id=i.product_id
          AND sm.type='sale_out'
          AND abs(sm.quantity-i.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id AND sm.type='sale_out'
  ) <> (
    SELECT count(*) FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id
  ) OR EXISTS (
    SELECT 1 FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id AND sm.type='sale_out'
      AND abs(COALESCE((
        SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
        WHERE a.stock_movement_id=sm.id AND a.direction='out'
      ),0)-sm.quantity)>0.000001
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن ترحيل POS قبل مطابقة كل سطر بيع وحركة تخصيص دفعاته بالكامل';
  END IF;

  -- A previously posted duplicate is returned without creating another journal.
  IF COALESCE(v_txn.is_posted,false) THEN
    IF v_txn.journal_entry_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.journal_entries je
      WHERE je.id=v_txn.journal_entry_id AND je.company_id=p_company_id
        AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        AND je.idempotency_key='pos:'||v_txn.id::text
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='معاملة POS مرتبطة بقيد مفقود أو غير مرحّل؛ يلزم إصلاح مرجعي قبل المتابعة';
    END IF;
    RETURN v_result || jsonb_build_object(
      'is_posted',true,'journal_entry_id',v_txn.journal_entry_id,'duplicate',true,
      'subtotal',v_txn.subtotal,'discount_amount',v_txn.discount_amount,
      'tax_amount',v_txn.tax_amount,'total_amount',v_txn.total_amount
    );
  END IF;

  IF v_txn.journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='يوجد رابط قيد على معاملة غير معلّمة كمرحّلة؛ أوقف الترحيل للمراجعة';
  END IF;

  IF v_txn.payment_method='cash'
     AND v_session.cash_box_id IS NOT NULL
     AND p_cash_box_id IS NOT NULL
     AND p_cash_box_id IS DISTINCT FROM v_session.cash_box_id THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='صندوق عملية البيع يجب أن يطابق صندوق جلسة الكاشير';
  END IF;
  v_effective_cash_box := CASE WHEN v_txn.payment_method='cash'
    THEN COALESCE(v_session.cash_box_id,p_cash_box_id,v_txn.cash_box_id) ELSE NULL END;
  IF v_txn.payment_method='cash' AND v_effective_cash_box IS NULL THEN
    SELECT cb.id INTO v_effective_cash_box
    FROM public.cash_boxes cb
    WHERE cb.company_id=p_company_id
      AND COALESCE(cb.is_default,false) AND COALESCE(cb.is_active,false)
      AND NOT COALESCE(cb.is_closed,false) AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
    ORDER BY cb.created_at,cb.id LIMIT 1;
  END IF;
  IF v_effective_cash_box IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_effective_cash_box AND cb.company_id=p_company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='الصندوق المحدد غير صالح لمعاملة نقاط البيع';
  END IF;
  IF v_txn.payment_method='cash' AND v_effective_cash_box IS NOT NULL
     AND v_session.cash_box_id IS NULL THEN
    UPDATE public.pos_sessions SET cash_box_id=v_effective_cash_box
    WHERE id=v_session.id AND status='open';
    v_session.cash_box_id:=v_effective_cash_box;
  END IF;
  IF v_txn.payment_method='cash'
     AND COALESCE(v_txn.is_posted,false)=false
     AND v_txn.cash_box_id IS DISTINCT FROM v_effective_cash_box THEN
    UPDATE public.pos_transactions
    SET cash_box_id=v_effective_cash_box
    WHERE id=v_txn.id AND company_id=p_company_id
      AND COALESCE(is_posted,false)=false;
    v_txn.cash_box_id:=v_effective_cash_box;
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id
  LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');

  v_base_total := COALESCE(v_txn.base_currency_total_amount,
                           round(COALESCE(v_txn.total_amount,0)/p_exchange_rate,2));
  v_base_tax := COALESCE(v_txn.base_currency_tax_amount,
                         round(COALESCE(v_txn.tax_amount,0)/p_exchange_rate,2));
  v_base_discount := COALESCE(v_txn.base_currency_discount_amount,
                              round(COALESCE(v_txn.discount_amount,0)/p_exchange_rate,2));
  v_base_cost := COALESCE(v_txn.base_currency_total_cost,v_txn.total_cost,0);
  IF v_base_total<=0 OR v_base_tax<0 OR v_base_discount<0 OR v_base_cost<0
     OR p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='القيم الأساسية المحفوظة لمعاملة POS غير صالحة للترحيل';
  END IF;

  SELECT id INTO v_receivable_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='1300'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  SELECT id INTO v_sales_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='4000'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_receivable_account IS NULL OR v_sales_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='حساب العملاء 1300 أو المبيعات 4000 غير مهيأ';
  END IF;

  v_base_net_sales := v_base_total-v_base_tax+v_base_discount;
  IF v_base_net_sales<0 THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='صافي المبيعات الأساسي غير صالح';
  END IF;

  v_details := jsonb_build_array(
    jsonb_build_object(
      'account_id',v_receivable_account,'debit',v_base_total,'credit',0,
      'party_id',p_customer_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
      'description','إثبات ذمة معاملة نقاط البيع '||v_txn.transaction_number
    ),
    jsonb_build_object(
      'account_id',v_sales_account,'debit',0,'credit',v_base_net_sales,
      'description','إيراد نقاط البيع '||v_txn.transaction_number
    )
  );

  IF v_base_discount>0 THEN
    SELECT id INTO v_discount_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='4020'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_discount_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب خصومات المبيعات 4020 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_discount_account,'debit',v_base_discount,'credit',0,
      'description','خصم معاملة نقاط البيع '||v_txn.transaction_number
    ));
  END IF;

  IF v_base_tax>0 THEN
    SELECT id INTO v_tax_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_tax_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='حساب ضريبة المبيعات 2140 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(jsonb_build_object(
      'account_id',v_tax_account,'debit',0,'credit',v_base_tax,
      'description','ضريبة معاملة نقاط البيع '||v_txn.transaction_number
    ));
  END IF;

  IF v_base_cost>0 THEN
    SELECT id INTO v_cogs_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='5000'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    SELECT id INTO v_inventory_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='1200'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_cogs_account IS NULL OR v_inventory_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='حساب تكلفة المبيعات 5000 أو المخزون 1200 غير مهيأ';
    END IF;
    v_details := v_details || jsonb_build_array(
      jsonb_build_object(
        'account_id',v_cogs_account,'debit',v_base_cost,'credit',0,
        'description','تكلفة بضاعة نقاط البيع '||v_txn.transaction_number
      ),
      jsonb_build_object(
        'account_id',v_inventory_account,'debit',0,'credit',v_base_cost,
        'description','تخفيض المخزون لنقاط البيع '||v_txn.transaction_number
      )
    );
  END IF;

  -- Match the existing application policy: cash and bank are settled immediately;
  -- card, transfer and wallet remain in the customer control account.
  IF v_txn.payment_method IN ('cash','bank') THEN
    IF v_txn.payment_method='cash' AND v_effective_cash_box IS NOT NULL THEN
      SELECT account_id INTO v_cash_box_account
      FROM public.cash_boxes
      WHERE id=v_effective_cash_box AND company_id=p_company_id;
    END IF;
    IF v_txn.payment_method='cash' THEN
      v_payment_account := COALESCE(v_cash_box_account,(
        SELECT id FROM public.chart_of_accounts
        WHERE company_id=p_company_id AND code='1100'
          AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1
      ));
    ELSE
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1110'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    END IF;
    IF v_payment_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='حساب الصندوق أو البنك غير مهيأ لطريقة الدفع';
    END IF;
    v_details := v_details || jsonb_build_array(
      jsonb_build_object(
        'account_id',v_receivable_account,'debit',0,'credit',v_base_total,
        'party_id',p_customer_id,'party_type',CASE WHEN p_customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
        'description','تسوية ذمة نقاط البيع '||v_txn.transaction_number
      ),
      jsonb_build_object(
        'account_id',v_payment_account,'debit',v_base_total,'credit',0,
        'cash_box_id',CASE WHEN v_txn.payment_method='cash' THEN v_effective_cash_box::text ELSE NULL END,
        'description','تحصيل نقاط البيع '||v_txn.transaction_number
      )
    );
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    p_company_id,p_period_id,COALESCE(v_txn.created_at::date,current_date),
    'ترحيل نقاط البيع '||v_txn.transaction_number,
    v_txn.transaction_number,p_user_id,'MANUAL',v_details,
    v_base_currency,1,v_effective_cash_box,NULL,p_branch_id,p_customer_id,
    'pos:'||v_txn.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='فشل ترحيل القيد المحاسبي لمعاملة نقاط البيع؛ تم إلغاء البيع وحركات المخزون بالكامل';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;

  UPDATE public.pos_transactions
  SET is_posted=true,journal_entry_id=v_journal_id,posted_at=now(),posting_error=NULL
  WHERE id=v_txn.id AND company_id=p_company_id
    AND COALESCE(is_posted,false)=false AND journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='تعارض أثناء تثبيت رابط القيد لمعاملة نقاط البيع';
  END IF;

  RETURN v_result || jsonb_build_object(
    'is_posted',true,'journal_entry_id',v_journal_id,
    'duplicate',COALESCE((v_result->>'duplicate')::boolean,false),
    'subtotal',v_txn.subtotal,'discount_amount',v_txn.discount_amount,
    'tax_amount',v_txn.tax_amount,'total_amount',v_txn.total_amount
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.create_pos_transaction_full_v2(
  uuid, uuid, uuid, uuid, uuid, text, jsonb, text, numeric, numeric,
  uuid, text, uuid, text, numeric, uuid
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_pos_transaction_full_v2(
  uuid, uuid, uuid, uuid, uuid, text, jsonb, text, numeric, numeric,
  uuid, text, uuid, text, numeric, uuid
) TO authenticated;
