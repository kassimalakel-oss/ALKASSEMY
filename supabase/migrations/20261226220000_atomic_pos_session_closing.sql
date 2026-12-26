BEGIN;

ALTER TABLE public.pos_sessions
  ADD COLUMN IF NOT EXISTS closing_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS closing_operation_id uuid;

CREATE UNIQUE INDEX IF NOT EXISTS pos_sessions_closing_journal_uidx
  ON public.pos_sessions(closing_journal_entry_id)
  WHERE closing_journal_entry_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.close_pos_session_v1(
  p_session_id uuid,
  p_actual_cash numeric,
  p_user_id uuid,
  p_notes text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid:=auth.uid();
  v_session public.pos_sessions%rowtype;
  v_profile record;
  v_period_id uuid;
  v_base_currency text;
  v_cash_currency text;
  v_rate numeric:=1;
  v_expected numeric;
  v_difference numeric;
  v_base_difference numeric;
  v_cash_account uuid;
  v_difference_account uuid;
  v_cash_box uuid;
  v_journal_details jsonb;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_operation_id uuid;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_session_id IS NULL OR p_actual_cash IS NULL
     OR p_actual_cash<0 OR p_user_id IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='بيانات إغلاق جلسة POS أو هوية المستخدم غير صالحة';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended('pos-session-close:'||p_session_id::text,0));

  SELECT * INTO v_session FROM public.pos_sessions
  WHERE id=p_session_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='جلسة نقاط البيع غير موجودة';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_session.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإغلاق جلسة هذه الشركة';
  END IF;
  IF v_session.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_session.company_id
         AND ub.branch_id=v_session.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إغلاق جلسة POS في هذا الفرع';
  END IF;

  IF v_session.status='closed' THEN
    IF v_session.closing_operation_id IS NOT NULL THEN
      RETURN jsonb_build_object('success',true,'duplicate',true,
        'session_id',v_session.id,'session',to_jsonb(v_session),
        'closing_journal_entry_id',v_session.closing_journal_entry_id,
        'actual_cash',v_session.actual_cash,'expected_cash',v_session.expected_cash,
        'cash_difference',v_session.cash_difference);
    END IF;
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='الجلسة مغلقة بمسار قديم دون معرّف إغلاق ذري؛ لا يمكن إعادة إغلاقها آلياً';
  END IF;
  IF v_session.status IS DISTINCT FROM 'open' THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='حالة جلسة POS لا تسمح بالإغلاق';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile FROM public.user_profiles up WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_session.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='المستخدم غير مخول لإغلاق جلسة هذه الشركة';
  END IF;
  IF v_session.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id=v_actor AND ub.company_id=v_session.company_id
         AND ub.branch_id=v_session.branch_id
         AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='ليس للمستخدم صلاحية إغلاق جلسة POS في هذا الفرع';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_transactions t
    WHERE t.session_id=v_session.id AND t.status='completed'
      AND (COALESCE(t.is_posted,false)=false OR t.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=t.journal_entry_id AND je.company_id=v_session.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
            AND je.idempotency_key='pos:'||t.id::text
        ))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق الجلسة قبل ترحيل جميع مبيعاتها ذرياً';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.pos_returns r
    WHERE r.session_id=v_session.id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
      AND (COALESCE(r.is_posted,false)=false OR r.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=r.journal_entry_id AND je.company_id=v_session.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
            AND je.idempotency_key='sales-return:'||r.id::text
        ))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق الجلسة قبل ترحيل جميع مرتجعاتها ذرياً';
  END IF;

  -- The session cash box is fixed by its first cash sale (or at session open).
  -- Do not silently switch to a newly-created default box at close.
  v_cash_box:=v_session.cash_box_id;
  IF v_cash_box IS NOT NULL THEN
    SELECT cb.currency_code,COALESCE(cb.exchange_rate,1),cb.account_id
      INTO v_cash_currency,v_rate,v_cash_account
    FROM public.cash_boxes cb
    WHERE cb.id=v_cash_box AND cb.company_id=v_session.company_id
      AND COALESCE(cb.is_active,false) AND NOT COALESCE(cb.is_closed,false)
      AND NOT COALESCE(cb.is_deleted,false)
    FOR UPDATE;
    IF NOT FOUND OR v_rate IS NULL OR v_rate<=0 THEN
      RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='صندوق جلسة POS غير صالح أو سعر صرفه غير صحيح';
    END IF;
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
  WHERE cs.company_id=v_session.company_id LIMIT 1;
  v_base_currency:=COALESCE(v_base_currency,'YER');
  IF v_cash_currency=v_base_currency AND abs(v_rate-1)>0.000001 THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='سعر صرف صندوق العملة الأساسية يجب أن يساوي واحداً';
  END IF;

  v_expected:=COALESCE(v_session.opening_balance,0)+COALESCE(v_session.total_cash,0);
  v_difference:=round(p_actual_cash-v_expected,2);
  v_base_difference:=round(abs(v_difference)/v_rate,2);

  IF v_cash_account IS NULL THEN
    SELECT id INTO v_cash_account FROM public.chart_of_accounts
    WHERE company_id=v_session.company_id AND code='1100'
      AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;
  END IF;
  SELECT id INTO v_difference_account FROM public.chart_of_accounts
  WHERE company_id=v_session.company_id AND code='5990'
    AND COALESCE(is_active,true) AND COALESCE(is_postable,true) LIMIT 1;

  v_journal_id:=NULL;
  IF abs(v_difference)>0.01 THEN
    IF v_cash_account IS NULL OR v_difference_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='حساب الصندوق 1100 أو فروقات الصندوق 5990 غير مهيأ';
    END IF;
    IF v_cash_box IS NOT NULL THEN
      SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
      WHERE fp.company_id=v_session.company_id AND COALESCE(fp.is_active,false)
        AND NOT COALESCE(fp.is_closed,false)
        AND current_date BETWEEN fp.start_date AND fp.end_date
      ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    ELSE
      SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
      WHERE fp.company_id=v_session.company_id AND COALESCE(fp.is_active,false)
        AND NOT COALESCE(fp.is_closed,false)
        AND current_date BETWEEN fp.start_date AND fp.end_date
      ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    END IF;
    IF v_period_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ إغلاق الجلسة';
    END IF;

    -- Positive difference is a cash surplus; negative difference is a shortage.
    IF v_difference>0 THEN
      v_journal_details:=jsonb_build_array(
        jsonb_build_object('account_id',v_cash_account,'debit',v_base_difference,'credit',0,
          'cash_box_id',v_cash_box::text,'description','إثبات فائض صندوق جلسة '||v_session.session_number),
        jsonb_build_object('account_id',v_difference_account,'debit',0,'credit',v_base_difference,
          'description','فائض صندوق جلسة '||v_session.session_number)
      );
    ELSE
      v_journal_details:=jsonb_build_array(
        jsonb_build_object('account_id',v_difference_account,'debit',v_base_difference,'credit',0,
          'description','عجز صندوق جلسة '||v_session.session_number),
        jsonb_build_object('account_id',v_cash_account,'debit',0,'credit',v_base_difference,
          'cash_box_id',v_cash_box::text,'description','تسوية عجز صندوق جلسة '||v_session.session_number)
      );
    END IF;

    v_journal_result:=public.post_journal_entry_v3(
      v_session.company_id,v_period_id,current_date,
      'تسوية إغلاق جلسة نقاط البيع '||v_session.session_number,
      'POS-CLOSE-'||v_session.session_number,v_actor,'ADJUSTMENT',
      v_journal_details,v_base_currency,1,v_cash_box,NULL,v_session.branch_id,NULL,
      'pos-close:'||v_session.id::text
    );
    IF COALESCE((v_journal_result->>'success')::boolean,false)=false
       OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='فشل قيد تسوية الجلسة؛ لم تُغلق الجلسة ولم تُسجل حركة الصندوق';
    END IF;
    v_journal_id:=(v_journal_result->>'entry_id')::uuid;

  END IF;

  v_operation_id:=(
    substr(md5('pos-session-close:'||v_session.id::text),1,8)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),9,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),13,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),17,4)||'-'||
    substr(md5('pos-session-close:'||v_session.id::text),21,12)
  )::uuid;

  UPDATE public.pos_sessions
  SET status='closed',closed_at=now(),actual_cash=p_actual_cash,
      expected_cash=v_expected,cash_difference=v_difference,
      closing_balance=p_actual_cash,closed_by=v_actor,cash_box_id=COALESCE(cash_box_id,v_cash_box),
      cash_difference_entry_created=(v_journal_id IS NOT NULL),
      closing_journal_entry_id=v_journal_id,
      closing_operation_id=v_operation_id,
      close_notes=NULLIF(left(btrim(COALESCE(p_notes,'')),2000),'')
  WHERE id=v_session.id AND status='open';
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='تغيرت حالة جلسة POS أثناء الإغلاق';
  END IF;
  SELECT * INTO v_session FROM public.pos_sessions WHERE id=v_session.id;

  RETURN jsonb_build_object('success',true,'duplicate',false,'session_id',v_session.id,
    'session',to_jsonb(v_session),
    'closing_journal_entry_id',v_journal_id,'expected_cash',v_expected,
    'actual_cash',p_actual_cash,'cash_difference',v_difference);
END;
$function$;

REVOKE ALL ON FUNCTION public.close_pos_session_v1(uuid,numeric,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.close_pos_session_v1(uuid,numeric,uuid,text) TO authenticated;

COMMIT;
