BEGIN;

ALTER TABLE public.pos_returns
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancellation_reason text,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid REFERENCES auth.users(id);

CREATE UNIQUE INDEX IF NOT EXISTS pos_returns_cancellation_journal_uidx
  ON public.pos_returns(cancellation_journal_entry_id)
  WHERE cancellation_journal_entry_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.cancel_pos_return_v1(
  p_return_id uuid,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_return public.pos_returns%rowtype;
  v_session public.pos_sessions%rowtype;
  v_sale public.pos_transactions%rowtype;
  v_refund_amount numeric;
  v_profile record;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_details jsonb;
  v_detail_count integer;
  v_debit numeric;
  v_credit numeric;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_movement record;
  v_direction text;
  v_reversal_type text;
  v_reason text;
  v_operation_id uuid;
BEGIN
  IF v_actor IS NULL OR p_return_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يجب تسجيل الدخول وتحديد مرتجع POS لإلغائه';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('pos-return-cancel:'||p_return_id::text,0));

  SELECT * INTO v_return FROM public.pos_returns
  WHERE id=p_return_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='مرتجع نقاط البيع غير موجود';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_return.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء مرتجع هذه الشركة';
  END IF;
  IF v_return.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_return.company_id
         AND ub.branch_id=v_return.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إلغاء مرتجع POS في هذا الفرع';
  END IF;

  IF COALESCE(v_return.status,'completed')='cancelled'
     AND v_return.cancellation_journal_entry_id IS NOT NULL
     AND v_return.cancellation_operation_id IS NOT NULL THEN
    RETURN jsonb_build_object('success',true,'duplicate',true,
      'return_id',v_return.id,'cancellation_journal_entry_id',v_return.cancellation_journal_entry_id);
  END IF;
  IF COALESCE(v_return.status,'completed') IN ('cancelled','canceled','voided')
     OR v_return.cancellation_journal_entry_id IS NOT NULL
     OR v_return.cancellation_operation_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حالة المرتجع لا تسمح بإلغاء آمن قابل للتكرار';
  END IF;
  IF COALESCE(v_return.is_posted,false)=false OR v_return.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن إلغاء مرتجع غير مرتبط بقيد محاسبي معتمد';
  END IF;

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_return.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.company_id IS DISTINCT FROM v_return.company_id
     OR v_session.branch_id IS DISTINCT FROM v_return.branch_id
     OR v_session.warehouse_id IS DISTINCT FROM v_return.warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة المرتجع غير متطابقة أو مغلقة؛ يلزم إجراء تسوية عكسية مستقلة';
  END IF;
  SELECT * INTO v_sale FROM public.pos_transactions
  WHERE id=v_return.original_transaction_id AND company_id=v_return.company_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='البيع الأصلي المرتبط بالمرتجع غير موجود';
  END IF;
  v_refund_amount:=GREATEST(COALESCE(v_return.total_amount,0)-COALESCE(v_return.discount_amount,0),0);

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_return.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء مرتجع هذه الشركة';
  END IF;
  IF v_return.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_return.company_id
         AND ub.branch_id=v_return.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إلغاء المرتجعات في هذا الفرع';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_return_items ri
    WHERE ri.return_id=v_return.id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=v_return.company_id
          AND sm.reference_type='pos_return' AND sm.reference_id=v_return.id
          AND sm.reference_line_id=ri.id AND sm.product_id=ri.product_id
          AND sm.type='return_in' AND abs(sm.quantity-ri.quantity)<=0.000001
          AND abs(COALESCE((
            SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
            WHERE a.stock_movement_id=sm.id AND a.direction='in'
          ),0)-sm.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=v_return.company_id
      AND sm.reference_type='pos_return' AND sm.reference_id=v_return.id
      AND sm.type='return_in'
  ) <> (
    SELECT count(*) FROM public.pos_return_items ri WHERE ri.return_id=v_return.id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء مرتجع POS قبل مطابقة كل سطر وحركة وتخصيص دفعاته';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.cash_box_id,je.is_posted,je.is_deleted
    INTO v_original FROM public.journal_entries je
  WHERE je.id=v_return.journal_entry_id FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_return.company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true
     OR NOT EXISTS (SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.id AND je.idempotency_key='sales-return:'||v_return.id::text) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='قيد مرتجع POS الأصلي غير صالح أو غير مرحّل';
  END IF;

  SELECT count(*),
    COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
    COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
  INTO v_detail_count,v_debit,v_credit
  FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_debit-v_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='قيد مرتجع POS فارغ أو غير متوازن';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس مرتجع نقاط البيع: '||COALESCE(jd.description,''),
    'party_id',jd.party_id,'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,'currency_code',COALESCE(jd.currency_code,'YER'),
    'exchange_rate',1
  ) ORDER BY jd.id)
  INTO v_details FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد تفاصيل لقيد مرتجع POS';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_return.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
  WHERE fp.company_id=v_return.company_id AND COALESCE(fp.is_active,false)
    AND NOT COALESCE(fp.is_closed,false)
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ إلغاء المرتجع';
  END IF;

  v_reason:=COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء مرتجع نقاط البيع '||COALESCE(v_return.return_number,v_return.id::text));
  v_operation_id:=(
    substr(md5('pos-return-cancel:'||v_return.id::text),1,8)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),9,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),13,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),17,4)||'-'||
    substr(md5('pos-return-cancel:'||v_return.id::text),21,12)
  )::uuid;

  v_journal_result:=public.post_journal_entry_v3(
    v_return.company_id,v_period_id,current_date,
    'إلغاء مرتجع نقاط البيع '||COALESCE(v_return.return_number,''),
    'CANCEL-POS-RETURN-'||replace(v_return.id::text,'-',''),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'pos-return-cancel:'||v_return.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل القيد العكسي؛ لم يتم إلغاء المرتجع أو المخزون';
  END IF;
  v_reversal_journal_id:=(v_journal_result->>'entry_id')::uuid;

  FOR v_movement IN
    SELECT sm.* FROM public.stock_movements sm
    WHERE sm.company_id=v_return.company_id
      AND sm.reference_id=v_return.id AND sm.reference_type='pos_return'
    ORDER BY sm.product_id,sm.warehouse_id,sm.id
    FOR UPDATE
  LOOP
    SELECT direction INTO v_direction
    FROM public.movement_type_direction WHERE type=v_movement.type;
    IF v_direction IS DISTINCT FROM 'in' THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='حركة مرتجع POS ليست حركة إدخال متوقعة؛ تم إلغاء العملية بالكامل';
    END IF;
    v_reversal_type:='reversal_out';
    IF NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction
      WHERE type=v_reversal_type AND direction='out'
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='نوع حركة عكس مرتجع POS غير مهيأ';
    END IF;
    IF EXISTS (SELECT 1 FROM public.stock_movements x WHERE x.reverses_movement_id=v_movement.id) THEN
      RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='توجد حركة عكسية سابقة لأحد أسطر مرتجع POS';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
      reference_type,reference_id,reference_line_id,movement_number,notes,
      created_by,period_id,batch_id,reverses_movement_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,v_movement.branch_id,
      v_reversal_type,v_movement.quantity,v_movement.unit_cost,v_movement.unit_price,
      'pos_return_cancellation',v_return.id,v_movement.reference_line_id,
      'REV-POS-RET-'||replace(v_movement.id::text,'-',''),
      'عكس حركة مرتجع نقاط البيع '||COALESCE(v_return.return_number,''),
      v_actor,v_period_id,v_movement.batch_id,v_movement.id,now()
    );
  END LOOP;

  UPDATE public.pos_sessions
  SET total_sales=COALESCE(total_sales,0)+v_refund_amount,
      total_cash=CASE WHEN v_sale.payment_method='cash'
        THEN COALESCE(total_cash,0)+v_refund_amount ELSE total_cash END,
      total_card=CASE WHEN v_sale.payment_method='card'
        THEN COALESCE(total_card,0)+v_refund_amount ELSE total_card END,
      total_transfer=CASE WHEN v_sale.payment_method IN ('bank','transfer')
        THEN COALESCE(total_transfer,0)+v_refund_amount ELSE total_transfer END,
      total_wallet=CASE WHEN v_sale.payment_method='wallet'
        THEN COALESCE(total_wallet,0)+v_refund_amount ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء عكس المرتجع';
  END IF;

  UPDATE public.pos_returns
  SET status='cancelled',cancellation_journal_entry_id=v_reversal_journal_id,
      cancellation_operation_id=v_operation_id,cancellation_reason=v_reason,
      cancelled_at=now(),cancelled_by=v_actor
  WHERE id=v_return.id AND company_id=v_return.company_id
    AND cancellation_operation_id IS NULL AND cancellation_journal_entry_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة مرتجع POS أثناء الإلغاء';
  END IF;

  RETURN jsonb_build_object('success',true,'duplicate',false,'return_id',v_return.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_operation_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_pos_return_v1(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_pos_return_v1(uuid,text) TO authenticated;

COMMIT;
