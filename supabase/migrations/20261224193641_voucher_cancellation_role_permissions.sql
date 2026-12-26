-- Enforce role-based module.action authorization for receipt/payment voucher cancellation.
-- Additive follow-up: preserves the existing atomic voucher RPC contract.
BEGIN;
CREATE OR REPLACE FUNCTION public.cancel_voucher_v1(
  p_voucher_kind text,p_voucher_id uuid,p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_company_id uuid;
  v_branch_id uuid;
  v_status text;
  v_voucher_number text;
  v_party_id uuid;
  v_amount numeric;
  v_rate numeric;
  v_base_amount numeric;
  v_party_original_count integer;
  v_party_original_amount numeric;
  v_party_original_valid boolean;
  v_journal_party_amount numeric;
  v_journal_id uuid;
  v_cancel_operation_id uuid;
  v_hash text;
  v_reason text;
  v_existing record;
  v_profile record;
  v_permission_module text;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_detail_count integer;
  v_base_debit numeric;
  v_base_credit numeric;
  v_details jsonb;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_party_tx_count integer;
  v_party_tx_valid boolean;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL OR p_voucher_kind NOT IN ('receipt','payment') OR p_voucher_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='نوع السند ومعرّفه وجلسة المستخدم مطلوبة للإلغاء';
  END IF;
  IF p_voucher_kind='receipt' THEN
    SELECT company_id,branch_id,status,voucher_number,party_id,amount,exchange_rate,journal_entry_id,
           cancellation_operation_id,cancellation_journal_entry_id
      INTO v_company_id,v_branch_id,v_status,v_voucher_number,v_party_id,v_amount,v_rate,v_journal_id,
           v_cancel_operation_id,v_reversal_journal_id
    FROM public.receipt_vouchers WHERE id=p_voucher_id FOR UPDATE;
  ELSE
    SELECT company_id,branch_id,status,voucher_number,party_id,amount,exchange_rate,journal_entry_id,
           cancellation_operation_id,cancellation_journal_entry_id
      INTO v_company_id,v_branch_id,v_status,v_voucher_number,v_party_id,v_amount,v_rate,v_journal_id,
           v_cancel_operation_id,v_reversal_journal_id
    FROM public.payment_vouchers WHERE id=p_voucher_id FOR UPDATE;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='السند غير موجود';
  END IF;

  v_reason := COALESCE(NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء سند '||COALESCE(v_voucher_number,p_voucher_id::text));
  v_hash := md5('voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text);
  v_cancel_operation_id := (
    substr(v_hash,1,8)||'-'||substr(v_hash,9,4)||'-'||substr(v_hash,13,4)||'-'||
    substr(v_hash,17,4)||'-'||substr(v_hash,21,12)
  )::uuid;
  v_hash := md5(jsonb_build_object('kind',p_voucher_kind,'voucher_id',p_voucher_id,'reason',v_reason)::text);

  PERFORM pg_advisory_xact_lock(hashtextextended(
    'voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text,0));
  SELECT company_id,role,user_type,is_active,role_id INTO v_profile
  FROM public.user_profiles WHERE id=v_actor;
  IF NOT FOUND OR NOT COALESCE(v_profile.is_active,false)
     OR v_profile.company_id IS DISTINCT FROM v_company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='المستخدم غير مخول لإلغاء سند هذه الشركة';
  END IF;
  -- Enforce the same module.action permission model used by Flutter roles.
  -- Missing, inactive, or unassigned permissions deny cancellation by default.
  v_permission_module := CASE WHEN p_voucher_kind='receipt'
    THEN 'receipt_vouchers' ELSE 'payment_vouchers' END;
  IF lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.role_permissions rp
       JOIN public.permissions p ON p.id=rp.permission_id
       WHERE rp.role_id=v_profile.role_id
         AND p.module=v_permission_module AND p.action='cancel'
         AND COALESCE(p.is_active,false)
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='ليس للمستخدم صلاحية إلغاء هذا النوع من السندات';
  END IF;
  IF v_branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub WHERE ub.user_id=v_actor
        AND ub.company_id=v_company_id AND ub.branch_id=v_branch_id
        AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='ليس للمستخدم صلاحية إلغاء السند في هذا الفرع';
  END IF;
  SELECT * INTO v_existing FROM public.offline_operation_inbox
  WHERE operation_id=v_cancel_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.operation_type<>p_voucher_kind||'_voucher.cancel'
       OR v_existing.payload_hash IS DISTINCT FROM v_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: عملية إلغاء السند مرتبطة ببيانات أو مستخدم مختلف';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='عملية إلغاء السند قيد المعالجة';
  END IF;

  IF v_status='cancelled' THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: السند ملغى مسبقاً دون عملية إلغاء مطابقة';
  END IF;
  IF v_status='draft' AND (v_journal_id IS NOT NULL OR EXISTS (
    SELECT 1 FROM public.journal_entries je
    WHERE je.company_id=v_company_id AND je.reference=v_voucher_number
      AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
  )) THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='المسودة مرتبطة بآثار قيد؛ لا يمكن إلغاؤها كمسودة';
  END IF;

  INSERT INTO public.offline_operation_inbox(operation_id,company_id,operation_type,payload_hash,status,created_by)
  VALUES(v_cancel_operation_id,v_company_id,p_voucher_kind||'_voucher.cancel',v_hash,'processing',v_actor);

  IF v_status='posted' THEN
    IF v_journal_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='لا يوجد قيد أصلي مرتبط بالسند؛ لا يمكن إلغاؤه بأمان';
    END IF;
    SELECT id,company_id,branch_id,period_id,cost_center_id,party_id,cash_box_id,is_posted,is_deleted
      INTO v_original FROM public.journal_entries WHERE id=v_journal_id FOR UPDATE;
    IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_company_id
       OR NOT COALESCE(v_original.is_posted,false) OR COALESCE(v_original.is_deleted,false) THEN
      RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='القيد الأصلي للسند غير صالح أو غير مرحّل';
    END IF;

    SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
      INTO v_base_currency
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
    WHERE cs.company_id=v_company_id LIMIT 1;
    v_base_currency := COALESCE(v_base_currency,'YER');
    IF v_rate IS NULL OR v_rate <= 0 THEN
      RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='سعر صرف السند غير صالح؛ تعذر تحديد مبلغ الإلغاء بالعملة الأساسية';
    END IF;
    v_base_amount := round(v_amount/v_rate,2);

    SELECT fp.id INTO v_period_id FROM public.fiscal_periods fp
    WHERE fp.company_id=v_company_id AND COALESCE(fp.is_active,false)
      AND NOT COALESCE(fp.is_closed,false) AND current_date BETWEEN fp.start_date AND fp.end_date
    ORDER BY fp.start_date DESC,fp.period_number DESC LIMIT 1 FOR UPDATE;
    IF v_period_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='لا توجد فترة مالية مفتوحة تشمل تاريخ الإلغاء';
    END IF;

    SELECT count(*),
      COALESCE(sum(COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))),0),
      COALESCE(sum(COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))),0)
      INTO v_detail_count,v_base_debit,v_base_credit
    FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
    IF v_detail_count=0 OR abs(v_base_debit-v_base_credit)>0.01 THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='القيد الأصلي فارغ أو غير متوازن؛ أُلغي الإجراء دون تغيير';
    END IF;

    SELECT jsonb_agg(jsonb_build_object(
      'account_id',jd.account_id,
      'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
      'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
      'description','عكس: '||COALESCE(jd.description,'سطر قيد السند'),
      'party_id',jd.party_id,'party_type',jd.party_type,
      'cash_box_id',jd.cash_box_id,'currency_code',v_base_currency,'exchange_rate',1
    ) ORDER BY jd.id) INTO v_details
    FROM public.journal_details jd WHERE jd.entry_id=v_original.id;
    IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
      RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا توجد تفاصيل للقيد الأصلي';
    END IF;

    v_journal_result := public.post_journal_entry_v3(
      v_company_id,v_period_id,current_date,'إلغاء سند '||v_voucher_number,
      'CANCEL-VOUCHER-'||replace(p_voucher_id::text,'-',''),v_actor,'REVERSAL',
      v_details,v_base_currency,1,v_original.cash_box_id,v_original.cost_center_id,
      v_original.branch_id,v_original.party_id,
      'voucher-cancel:'||p_voucher_kind||':'||p_voucher_id::text
    );
    IF COALESCE((v_journal_result->>'success')::boolean,false)=false
       OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إنشاء القيد العكسي للسند';
    END IF;
    v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;

    IF v_party_id IS NOT NULL THEN
      SELECT count(*),min(pt.amount),
        COALESCE(bool_and(
          pt.party_id=v_party_id AND pt.company_id=v_company_id
          AND pt.type=CASE WHEN p_voucher_kind='receipt' THEN 'credit' ELSE 'debit' END
          AND COALESCE(pt.is_posted,false)
        ),false)
      INTO v_party_original_count,v_party_original_amount,v_party_original_valid
      FROM public.party_transactions pt
      WHERE pt.party_id=v_party_id AND pt.reference_id=p_voucher_id
        AND pt.reference_type=p_voucher_kind||'_voucher'
        AND pt.reference_number=v_voucher_number;
      IF v_party_original_count<>1 OR NOT v_party_original_valid
         OR v_party_original_amount IS NULL OR v_party_original_amount<=0 THEN
        RAISE EXCEPTION USING ERRCODE='23514',
          MESSAGE='الحركة الأصلية للطرف مفقودة أو غير متطابقة؛ تعذر تحديد مبلغ الإلغاء بأمان';
      END IF;

      SELECT COALESCE(sum(
        CASE WHEN p_voucher_kind='receipt'
          THEN COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))
          ELSE COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))
        END
      ),0)
      INTO v_journal_party_amount
      FROM public.journal_details jd
      WHERE jd.entry_id=v_original.id AND jd.party_id=v_party_id;
      IF abs(v_journal_party_amount-v_party_original_amount)>0.01 THEN
        RAISE EXCEPTION USING ERRCODE='23514',
          MESSAGE='مبلغ حركة الطرف الأصلية لا يطابق مبلغ الطرف في القيد؛ تعذر الإلغاء بأمان';
      END IF;
      v_base_amount := v_party_original_amount;

      SELECT count(*),
        COALESCE(bool_and(
          pt.party_id=v_party_id AND pt.company_id=v_company_id
          AND pt.amount=v_base_amount
          AND pt.type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
          AND COALESCE(pt.is_posted,false)
        ),false)
      INTO v_party_tx_count,v_party_tx_valid
      FROM public.party_transactions pt
      WHERE pt.party_id=v_party_id AND pt.reference_id=p_voucher_id
        AND pt.reference_type=p_voucher_kind||'_voucher'
        AND pt.reference_number='CANCEL-'||v_voucher_number;
      IF v_party_tx_count=0 THEN
        INSERT INTO public.party_transactions(
          party_id,reference_id,reference_type,reference_number,amount,type,
          transaction_date,description,is_posted,posted_at,posted_by,
          company_id,created_at,updated_at
        ) VALUES (
          v_party_id,p_voucher_id,p_voucher_kind||'_voucher',
          'CANCEL-'||v_voucher_number,v_base_amount,
          CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END,
          current_date,'عكس سند '||v_voucher_number,true,now(),v_actor,
          v_company_id,now(),now()
        );
      ELSIF v_party_tx_count<>1 OR NOT v_party_tx_valid THEN
        RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: توجد حركة عكسية سابقة غير متطابقة';
      END IF;
    END IF;
  ELSIF v_status<>'draft' THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: حالة السند لا تسمح بالإلغاء';
  END IF;

  IF p_voucher_kind='receipt' THEN
    UPDATE public.receipt_vouchers SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status=v_status;
  ELSE
    UPDATE public.payment_vouchers SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,updated_at=now()
    WHERE id=p_voucher_id AND company_id=v_company_id AND status=v_status;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة السند أثناء الإلغاء؛ أعد المحاولة';
  END IF;

  -- Reassert the base-currency amount after the voucher status transition.
  -- The update is inside the same transaction as the reversal journal and stock effects.
  IF v_status='posted' AND v_party_id IS NOT NULL THEN
    UPDATE public.party_transactions
    SET amount=v_base_amount,updated_at=now()
    WHERE party_id=v_party_id AND company_id=v_company_id
      AND reference_id=p_voucher_id
      AND reference_type=p_voucher_kind||'_voucher'
      AND reference_number='CANCEL-'||v_voucher_number
      AND type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
      AND COALESCE(is_posted,false);
    IF NOT FOUND OR (
      SELECT count(*) FROM public.party_transactions
      WHERE party_id=v_party_id AND company_id=v_company_id
        AND reference_id=p_voucher_id
        AND reference_type=p_voucher_kind||'_voucher'
        AND reference_number='CANCEL-'||v_voucher_number
        AND type=CASE WHEN p_voucher_kind='receipt' THEN 'debit' ELSE 'credit' END
        AND COALESCE(is_posted,false)
        AND abs(amount-v_base_amount)>0.01
    )>0 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تعذر تثبيت مبلغ حركة الطرف العكسية بالعملة الأساسية بعد تحديث حالة السند';
    END IF;
  END IF;

  v_result := jsonb_build_object('success',true,'voucher_kind',p_voucher_kind,
    'voucher_id',p_voucher_id,'voucher_number',v_voucher_number,
    'original_journal_entry_id',v_journal_id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_cancel_operation_id,'duplicate',false);
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
  WHERE operation_id=v_cancel_operation_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_voucher_v1(text,uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.cancel_voucher_v1(text,uuid,text) TO authenticated;
COMMIT;
