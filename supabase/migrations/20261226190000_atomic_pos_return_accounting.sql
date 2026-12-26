BEGIN;

ALTER TABLE public.pos_returns
  ADD COLUMN IF NOT EXISTS journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS is_posted boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS posted_at timestamptz,
  ADD COLUMN IF NOT EXISTS posting_error text,
  ADD COLUMN IF NOT EXISTS cash_box_id uuid REFERENCES public.cash_boxes(id);

CREATE UNIQUE INDEX IF NOT EXISTS pos_returns_journal_entry_id_uidx
  ON public.pos_returns(journal_entry_id) WHERE journal_entry_id IS NOT NULL;

ALTER FUNCTION public.create_pos_return_full_v1(
  uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric
) RENAME TO create_pos_return_full_v1_core;

REVOKE ALL ON FUNCTION public.create_pos_return_full_v1_core(
  uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric
) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.create_pos_return_full_v1(
  p_original_transaction_id uuid,
  p_session_id uuid,
  p_company_id uuid,
  p_branch_id uuid,
  p_warehouse_id uuid,
  p_user_id uuid,
  p_return_number text,
  p_items jsonb,
  p_reason text,
  p_period_id uuid,
  p_currency text,
  p_exchange_rate numeric,
  p_cash_box_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_result jsonb;
  v_sorted_items jsonb;
  v_return_id uuid;
  v_return public.pos_returns%rowtype;
  v_original public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
  v_actor uuid := auth.uid();
  v_base_currency text;
  v_total numeric;
  v_refund_amount numeric;
  v_tax numeric;
  v_discount numeric;
  v_net numeric;
  v_total_base numeric;
  v_tax_base numeric;
  v_discount_base numeric;
  v_returned_cost_base numeric;
  v_return_account uuid;
  v_customer_account uuid;
  v_tax_account uuid;
  v_discount_account uuid;
  v_inventory_account uuid;
  v_cogs_account uuid;
  v_cash_account uuid;
  v_details jsonb := '[]'::jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_effective_cash_box uuid;
  v_is_cash boolean;
BEGIN
  IF v_actor IS NULL OR (p_user_id IS NOT NULL AND p_user_id<>v_actor) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='هوية مستخدم مرتجع نقاط البيع غير مطابقة للجلسة';
  END IF;

  SELECT jsonb_agg(value ORDER BY value->>'source_item_id')
    INTO v_sorted_items
  FROM jsonb_array_elements(p_items);
  v_result := public.create_pos_return_full_v1_core(
    p_original_transaction_id,p_session_id,p_company_id,p_branch_id,p_warehouse_id,
    p_user_id,p_return_number,COALESCE(v_sorted_items,p_items),p_reason,p_period_id,p_currency,p_exchange_rate
  );

  IF COALESCE((v_result->>'success')::boolean,false)=false
     OR NULLIF(v_result->>'return_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='تعذر إنشاء مرتجع نقاط البيع';
  END IF;
  v_return_id := (v_result->>'return_id')::uuid;

  SELECT * INTO v_return FROM public.pos_returns
  WHERE id=v_return_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='مرتجع نقاط البيع غير موجود بعد الإنشاء';
  END IF;
  IF v_return.session_id IS DISTINCT FROM p_session_id
     OR v_return.original_transaction_id IS DISTINCT FROM p_original_transaction_id
     OR v_return.branch_id IS DISTINCT FROM p_branch_id
     OR v_return.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='معرّف المرتجع موجود لكنه مرتبط بجلسة أو بيع أو فرع أو مخزن مختلف';
  END IF;
  IF COALESCE(v_return.status,'completed') IN ('cancelled','canceled','voided') THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إعادة اعتماد مرتجع POS سبق إلغاؤه';
  END IF;

  SELECT * INTO v_original FROM public.pos_transactions
  WHERE id=p_original_transaction_id AND company_id=p_company_id FOR UPDATE;
  IF NOT FOUND OR v_original.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_original.is_voided,false)
     OR COALESCE(v_original.is_posted,false)=false
     OR v_original.journal_entry_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.journal_entry_id AND je.company_id=p_company_id
         AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
         AND je.idempotency_key='pos:'||v_original.id::text
     )
     OR v_original.warehouse_id IS DISTINCT FROM p_warehouse_id
     OR v_original.branch_id IS DISTINCT FROM p_branch_id THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='عملية البيع الأصلية غير صالحة أو لا تطابق فرع ومستودع المرتجع';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.branch_id IS DISTINCT FROM p_branch_id
     OR v_session.warehouse_id IS DISTINCT FROM p_warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة POS لا تطابق فرع ومستودع المرتجع أو أنها مغلقة';
  END IF;
  IF v_original.payment_method='cash'
     AND v_session.cash_box_id IS NOT NULL
     AND p_cash_box_id IS NOT NULL
     AND p_cash_box_id IS DISTINCT FROM v_session.cash_box_id THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='صندوق رد المرتجع يجب أن يطابق صندوق جلسة الكاشير';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_return_items ri
    WHERE ri.return_id=v_return_id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=p_company_id AND sm.reference_type='pos_return'
          AND sm.reference_id=v_return_id AND sm.reference_line_id=ri.id
          AND sm.product_id=ri.product_id AND sm.type='return_in'
          AND abs(sm.quantity-ri.quantity)<=0.000001
          AND abs(COALESCE((
            SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
            WHERE a.stock_movement_id=sm.id AND a.direction='in'
          ),0)-sm.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=p_company_id AND sm.reference_type='pos_return'
      AND sm.reference_id=v_return_id AND sm.type='return_in'
  ) <> (
    SELECT count(*) FROM public.pos_return_items ri WHERE ri.return_id=v_return_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن ترحيل مرتجع POS قبل مطابقة كل سطر مع حركة إرجاع وتخصيص دفعاتها';
  END IF;

  IF v_return.journal_entry_id IS NOT NULL OR COALESCE(v_return.is_posted,false) THEN
    IF v_return.journal_entry_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.journal_entries je
      WHERE je.id=v_return.journal_entry_id AND je.company_id=p_company_id
        AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        AND je.idempotency_key='sales-return:'||v_return.id::text
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='مرتجع POS مرتبط بقيد مفقود أو غير مرحّل';
    END IF;
    RETURN v_result || jsonb_build_object(
      'is_posted',true,'journal_entry_id',v_return.journal_entry_id,'duplicate',true
    );
  END IF;

  v_effective_cash_box := CASE
    WHEN v_original.payment_method='cash'
      THEN COALESCE(v_session.cash_box_id,p_cash_box_id,v_original.cash_box_id)
    ELSE NULL END;
  v_is_cash := v_original.payment_method IN ('cash','bank');
  IF v_original.payment_method='cash' AND v_effective_cash_box IS NULL THEN
    SELECT cb.id INTO v_effective_cash_box
    FROM public.cash_boxes cb
    WHERE cb.company_id=p_company_id
      AND COALESCE(cb.is_default,false) AND COALESCE(cb.is_active,false)
      AND NOT COALESCE(cb.is_closed,false) AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
    ORDER BY cb.created_at,cb.id LIMIT 1;
  END IF;

  IF v_effective_cash_box IS NOT NULL AND v_session.cash_box_id IS NULL THEN
    UPDATE public.pos_sessions SET cash_box_id=v_effective_cash_box
    WHERE id=v_session.id AND status='open';
    v_session.cash_box_id:=v_effective_cash_box;
  END IF;

  IF v_effective_cash_box IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id=v_effective_cash_box AND cb.company_id=p_company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
      AND (cb.branch_id IS NULL OR cb.branch_id=p_branch_id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='صندوق رد مرتجع نقاط البيع غير صالح';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=p_company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT COALESCE(r.total_amount,0),
         COALESCE(sum(i.tax_amount),0),
         COALESCE(sum(i.discount_amount),0),
         COALESCE(sum(i.quantity*COALESCE(i.cost_per_unit_base,i.cost_per_unit,0)),0)
    INTO v_total,v_tax,v_discount,v_returned_cost_base
  FROM public.pos_returns r
  LEFT JOIN public.pos_return_items i ON i.return_id=r.id
  WHERE r.id=v_return_id
  GROUP BY r.total_amount;

  IF v_total<=0 OR v_tax<0 OR v_discount<0 OR v_tax+v_discount>v_total+0.01
     OR p_exchange_rate IS NULL OR p_exchange_rate<=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='إجمالي أو ضريبة أو خصم أو تكلفة مرتجع POS غير صالحة';
  END IF;
  v_refund_amount:=v_total-v_discount;
  v_total_base:=round(v_total/p_exchange_rate,2);
  v_tax_base:=round(v_tax/p_exchange_rate,2);
  v_discount_base:=round(v_discount/p_exchange_rate,2);
  v_net:=v_total_base-v_tax_base-v_discount_base;
  IF v_net<0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='صافي مردودات المبيعات غير صالح';
  END IF;

  SELECT id INTO v_return_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='4010'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  SELECT id INTO v_customer_account FROM public.chart_of_accounts
  WHERE company_id=p_company_id AND code='1300'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  IF v_return_account IS NULL OR v_customer_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب مردودات المبيعات 4010 أو العملاء 1300 غير مهيأ';
  END IF;

  v_details:=jsonb_build_array();
  IF v_net>0 THEN
    v_details:=v_details||jsonb_build_array(jsonb_build_object(
      'account_id',v_return_account,'debit',v_net,'credit',0,
      'description','مردودات نقاط البيع - '||v_return.return_number
    ));
  END IF;
  IF v_tax_base>0 THEN
    SELECT id INTO v_tax_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='2140'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_tax_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب ضريبة المبيعات 2140 غير مهيأ';
    END IF;
    v_details:=v_details||jsonb_build_array(jsonb_build_object(
      'account_id',v_tax_account,'debit',v_tax_base,'credit',0,
      'description','عكس ضريبة مرتجع نقاط البيع - '||v_return.return_number
    ));
  END IF;

  IF v_is_cash THEN
    IF v_original.payment_method='bank' THEN
      SELECT id INTO v_cash_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1110'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    ELSIF v_effective_cash_box IS NOT NULL THEN
      SELECT account_id INTO v_cash_account FROM public.cash_boxes
      WHERE id=v_effective_cash_box AND company_id=p_company_id;
    ELSE
      SELECT id INTO v_cash_account FROM public.chart_of_accounts
      WHERE company_id=p_company_id AND code='1100'
        AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    END IF;
    IF v_cash_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب رد النقدية أو البنك غير مهيأ';
    END IF;
  ELSE
    v_cash_account:=v_customer_account;
  END IF;

  v_details:=v_details||jsonb_build_array(jsonb_build_object(
    'account_id',v_cash_account,'debit',0,'credit',v_total_base-v_discount_base,
    'party_id',CASE WHEN NOT v_is_cash THEN v_original.customer_id::text ELSE NULL END,
    'party_type',CASE WHEN NOT v_is_cash AND v_original.customer_id IS NOT NULL THEN 'customer' ELSE NULL END,
    'cash_box_id',CASE WHEN v_original.payment_method='cash' THEN v_effective_cash_box::text ELSE NULL END,
    'description','رد قيمة مرتجع نقاط البيع - '||v_return.return_number
  ));

  IF v_returned_cost_base>0 THEN
    SELECT id INTO v_inventory_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='1200'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    SELECT id INTO v_cogs_account FROM public.chart_of_accounts
    WHERE company_id=p_company_id AND code='5000'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
    IF v_inventory_account IS NULL OR v_cogs_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب المخزون 1200 أو تكلفة المبيعات 5000 غير مهيأ';
    END IF;
    v_details:=v_details||jsonb_build_array(
      jsonb_build_object('account_id',v_inventory_account,'debit',v_returned_cost_base,'credit',0,
        'description','استعادة تكلفة مخزون مرتجع نقاط البيع - '||v_return.return_number),
      jsonb_build_object('account_id',v_cogs_account,'debit',0,'credit',v_returned_cost_base,
        'description','عكس تكلفة المبيعات لمرتجع نقاط البيع - '||v_return.return_number)
    );
  END IF;

  v_journal_result:=public.post_journal_entry_v3(
    p_company_id,p_period_id,COALESCE(v_return.created_at::date,current_date),
    'مرتجع نقاط البيع رقم '||v_return.return_number,
    v_return.return_number,v_actor,'ADJUSTMENT',v_details,v_base_currency,1,
    v_effective_cash_box,NULL,p_branch_id,v_original.customer_id,
    'sales-return:'||v_return_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='فشل القيد المحاسبي؛ تم التراجع عن مرتجع نقاط البيع وحركات المخزون';
  END IF;
  v_journal_id:=(v_journal_result->>'entry_id')::uuid;

  IF COALESCE(v_session.total_sales,0)+0.01<v_refund_amount
     OR (v_original.payment_method='cash' AND COALESCE(v_session.total_cash,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method='card' AND COALESCE(v_session.total_card,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method IN ('bank','transfer') AND COALESCE(v_session.total_transfer,0)+0.01<(v_total-v_discount))
     OR (v_original.payment_method='wallet' AND COALESCE(v_session.total_wallet,0)+0.01<(v_total-v_discount)) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='إجماليات جلسة POS لا تغطي قيمة المرتجع؛ تم إيقاف الترحيل للمراجعة';
  END IF;

  UPDATE public.pos_sessions
  SET total_sales=GREATEST(COALESCE(total_sales,0)-v_refund_amount,0),
      total_cash=CASE WHEN v_original.payment_method='cash'
        THEN GREATEST(COALESCE(total_cash,0)-(v_total-v_discount),0) ELSE total_cash END,
      total_card=CASE WHEN v_original.payment_method='card'
        THEN GREATEST(COALESCE(total_card,0)-(v_total-v_discount),0) ELSE total_card END,
      total_transfer=CASE WHEN v_original.payment_method IN ('bank','transfer')
        THEN GREATEST(COALESCE(total_transfer,0)-(v_total-v_discount),0) ELSE total_transfer END,
      total_wallet=CASE WHEN v_original.payment_method='wallet'
        THEN GREATEST(COALESCE(total_wallet,0)-(v_total-v_discount),0) ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء تحديث إجماليات المرتجع';
  END IF;

  UPDATE public.pos_returns
  SET journal_entry_id=v_journal_id,is_posted=true,posted_at=now(),
      posting_error=NULL,cash_box_id=v_effective_cash_box,
      discount_amount=v_discount,tax_amount=v_tax
  WHERE id=v_return_id AND company_id=p_company_id
    AND COALESCE(is_posted,false)=false AND journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تعارض أثناء تثبيت قيد مرتجع نقاط البيع';
  END IF;

  RETURN v_result||jsonb_build_object(
    'is_posted',true,'journal_entry_id',v_journal_id,'duplicate',COALESCE((v_result->>'duplicate')::boolean,false)
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.create_pos_return_full_v1(
  uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid
) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_pos_return_full_v1(
  uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid
) TO authenticated;

COMMIT;
