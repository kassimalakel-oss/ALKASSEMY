BEGIN;

ALTER TABLE public.pos_transactions
  ADD COLUMN IF NOT EXISTS is_voided boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS void_reason text,
  ADD COLUMN IF NOT EXISTS voided_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS voided_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

CREATE UNIQUE INDEX IF NOT EXISTS pos_transactions_cancellation_journal_uidx
  ON public.pos_transactions(cancellation_journal_entry_id)
  WHERE cancellation_journal_entry_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.cancel_pos_transaction_v1(
  p_transaction_id uuid,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_txn public.pos_transactions%rowtype;
  v_session public.pos_sessions%rowtype;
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
  v_stock_count integer;
  v_item_count integer;
BEGIN
  IF v_actor IS NULL OR p_transaction_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='يجب تسجيل الدخول وتحديد معاملة POS لإلغائها';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('pos-cancel:'||p_transaction_id::text,0)
  );

  SELECT * INTO v_txn FROM public.pos_transactions
  WHERE id=p_transaction_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='معاملة نقاط البيع غير موجودة';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_txn.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء معاملة هذه الشركة';
  END IF;
  IF v_txn.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_txn.company_id
         AND ub.branch_id=v_txn.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية الإلغاء في هذا الفرع';
  END IF;

  IF COALESCE(v_txn.is_voided,false) THEN
    IF v_txn.cancellation_journal_entry_id IS NOT NULL
       AND v_txn.cancellation_operation_id IS NOT NULL THEN
      RETURN jsonb_build_object(
        'success',true,'duplicate',true,'transaction_id',v_txn.id,
        'cancellation_journal_entry_id',v_txn.cancellation_journal_entry_id
      );
    END IF;
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='المعاملة معلّمة كملغاة دون سجل إلغاء محاسبي مكتمل؛ يلزم تدقيق يدوي';
  END IF;

  IF v_txn.status IS DISTINCT FROM 'completed'
     OR COALESCE(v_txn.is_posted,false)=false
     OR v_txn.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء معاملة غير مكتملة أو غير مرتبطة بقيد محاسبي معتمد';
  END IF;

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=v_txn.session_id FOR UPDATE;
  IF NOT FOUND OR v_session.status IS DISTINCT FROM 'open'
     OR v_session.company_id IS DISTINCT FROM v_txn.company_id
     OR v_session.branch_id IS DISTINCT FROM v_txn.branch_id
     OR v_session.warehouse_id IS DISTINCT FROM v_txn.warehouse_id THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة البيع غير متطابقة أو مغلقة؛ استخدم مستنداً عكسياً في فترة مفتوحة';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_returns r
    WHERE r.original_transaction_id=v_txn.id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء البيع قبل إلغاء مرتجعاته المرتبطة أولاً';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_txn.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإلغاء معاملة هذه الشركة';
  END IF;
  IF v_txn.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_txn.company_id
         AND ub.branch_id=v_txn.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية الإلغاء في هذا الفرع';
  END IF;

  SELECT count(*) INTO v_item_count
  FROM public.pos_transaction_items WHERE transaction_id=v_txn.id;
  SELECT count(*) INTO v_stock_count
  FROM public.stock_movements
  WHERE company_id=v_txn.company_id
    AND reference_type='pos_transaction' AND reference_id=v_txn.id
    AND type='sale_out' AND reference_line_id IS NOT NULL;
  IF v_item_count=0 OR v_stock_count<>v_item_count OR EXISTS (
    SELECT 1 FROM public.pos_transaction_items i
    WHERE i.transaction_id=v_txn.id AND NOT EXISTS (
      SELECT 1 FROM public.stock_movements sm
      WHERE sm.company_id=v_txn.company_id
        AND sm.reference_type='pos_transaction'
        AND sm.reference_id=v_txn.id
        AND sm.reference_line_id=i.id
        AND sm.product_id=i.product_id
        AND sm.type='sale_out'
        AND abs(sm.quantity-i.quantity)<=0.000001
    )
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن الإلغاء: حركات المخزون لا تطابق جميع أسطر البيع تطابقاً كاملاً';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.stock_movements sm
    JOIN public.pos_transaction_items i ON i.id=sm.reference_line_id
    WHERE i.transaction_id=v_txn.id
      AND EXISTS(SELECT 1 FROM public.stock_movements rev WHERE rev.reverses_movement_id=sm.id)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='توجد حركة مخزون عكسية سابقة؛ يلزم تدقيق حالة الإلغاء';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.cash_box_id,je.is_posted,je.is_deleted
    INTO v_original FROM public.journal_entries je
  WHERE je.id=v_txn.journal_entry_id FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_txn.company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true
     OR NOT EXISTS (SELECT 1 FROM public.journal_entries je
       WHERE je.id=v_original.id AND je.idempotency_key='pos:'||v_txn.id::text) THEN
    RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='القيد الأصلي غير صالح أو غير مرحّل';
  END IF;

  SELECT count(*),
    COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
    COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
  INTO v_detail_count,v_debit,v_credit
  FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_debit-v_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='القيد الأصلي فارغ أو غير متوازن';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس بيع نقاط البيع: '||COALESCE(jd.description,''),
    'party_id',jd.party_id,'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,'currency_code',COALESCE(jd.currency_code,'YER'),
    'exchange_rate',1
  ) ORDER BY jd.id)
  INTO v_details FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا توجد تفاصيل للقيد الأصلي';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_txn.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');

  SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
  WHERE fp.company_id=v_txn.company_id AND COALESCE(fp.is_active,false)
    AND NOT COALESCE(fp.is_closed,false)
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ الإلغاء';
  END IF;

  v_reason:=COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء معاملة نقاط البيع '||COALESCE(v_txn.transaction_number,v_txn.id::text));
  v_operation_id:=(
    substr(md5('pos-cancel:'||v_txn.id::text),1,8)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),9,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),13,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),17,4)||'-'||
    substr(md5('pos-cancel:'||v_txn.id::text),21,12)
  )::uuid;

  v_journal_result:=public.post_journal_entry_v3(
    v_txn.company_id,v_period_id,current_date,
    'إلغاء معاملة نقاط البيع '||COALESCE(v_txn.transaction_number,''),
    'CANCEL-POS-'||replace(v_txn.id::text,'-',''),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'pos-cancel:'||v_txn.id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='فشل إنشاء القيد العكسي؛ لم يتم إلغاء البيع أو المخزون';
  END IF;
  v_reversal_journal_id:=(v_journal_result->>'entry_id')::uuid;

  FOR v_movement IN
    SELECT sm.* FROM public.stock_movements sm
    WHERE sm.company_id=v_txn.company_id
      AND sm.reference_type='pos_transaction'
      AND sm.reference_id=v_txn.id
      AND sm.type='sale_out'
    ORDER BY sm.product_id,sm.warehouse_id,sm.id
    FOR UPDATE
  LOOP
    SELECT direction INTO v_direction
    FROM public.movement_type_direction WHERE type=v_movement.type;
    IF v_direction IS DISTINCT FROM 'out' OR NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction
      WHERE type='reversal_in' AND direction='in'
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='نوع الحركة العكسية للمخزون غير مهيأ';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,branch_id,type,quantity,unit_cost,unit_price,
      reference_type,reference_id,reference_line_id,movement_number,notes,
      created_by,period_id,batch_id,reverses_movement_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,v_movement.branch_id,
      'reversal_in',v_movement.quantity,v_movement.unit_cost,v_movement.unit_price,
      'pos_transaction_cancellation',v_txn.id,v_movement.reference_line_id,
      'REV-POS-'||replace(v_movement.id::text,'-',''),
      'عكس حركة بيع نقاط البيع '||COALESCE(v_txn.transaction_number,''),
      v_actor,v_period_id,v_movement.batch_id,v_movement.id,now()
    );
  END LOOP;

  IF COALESCE(v_session.total_sales,0)+0.01<COALESCE(v_txn.total_amount,0)
     OR COALESCE(v_session.total_transactions,0)<1
     OR (v_txn.payment_method='cash' AND COALESCE(v_session.total_cash,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method='card' AND COALESCE(v_session.total_card,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method IN ('bank','transfer') AND COALESCE(v_session.total_transfer,0)+0.01<COALESCE(v_txn.total_amount,0))
     OR (v_txn.payment_method='wallet' AND COALESCE(v_session.total_wallet,0)+0.01<COALESCE(v_txn.total_amount,0)) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='إجماليات جلسة POS لا تطابق مبلغ البيع؛ تم إيقاف الإلغاء للمراجعة';
  END IF;

  UPDATE public.pos_sessions
  SET total_sales=GREATEST(COALESCE(total_sales,0)-COALESCE(v_txn.total_amount,0),0),
      total_transactions=GREATEST(COALESCE(total_transactions,0)-1,0),
      total_cash=CASE WHEN v_txn.payment_method='cash'
        THEN GREATEST(COALESCE(total_cash,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_cash END,
      total_card=CASE WHEN v_txn.payment_method='card'
        THEN GREATEST(COALESCE(total_card,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_card END,
      total_transfer=CASE WHEN v_txn.payment_method IN ('bank','transfer')
        THEN GREATEST(COALESCE(total_transfer,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_transfer END,
      total_wallet=CASE WHEN v_txn.payment_method='wallet'
        THEN GREATEST(COALESCE(total_wallet,0)-COALESCE(v_txn.total_amount,0),0) ELSE total_wallet END
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت جلسة POS أثناء تحديث إجماليات الإلغاء';
  END IF;

  UPDATE public.pos_transactions
  SET is_voided=true,void_reason=v_reason,voided_by=v_actor,voided_at=now(),
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancellation_operation_id=v_operation_id,cancellation_reason=v_reason
  WHERE id=v_txn.id AND company_id=v_txn.company_id
    AND COALESCE(is_voided,false)=false;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة معاملة POS أثناء الإلغاء';
  END IF;

  RETURN jsonb_build_object(
    'success',true,'duplicate',false,'transaction_id',v_txn.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_operation_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_pos_transaction_v1(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_pos_transaction_v1(uuid,text) TO authenticated;

COMMIT;
