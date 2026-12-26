DROP FUNCTION IF EXISTS public.cancel_sales_invoice_v1(uuid, uuid, text);

CREATE OR REPLACE FUNCTION public.cancel_sales_invoice_v1(p_invoice_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid;
  v_invoice record;
  v_profile record;
  v_original record;
  v_period_id uuid;
  v_base_currency text;
  v_reason text;
  v_operation_hash text;
  v_operation_id uuid;
  v_payload_hash text;
  v_existing record;
  v_detail_count integer;
  v_base_debit numeric;
  v_base_credit numeric;
  v_details jsonb;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_party_tx_count integer;
  v_party_tx_amount numeric;
  v_party_reversal_count integer;
  v_movement record;
  v_result jsonb;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'يجب تسجيل الدخول لإلغاء فاتورة البيع';
  END IF;

  IF p_invoice_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'معرّف فاتورة البيع مطلوب';
  END IF;

  SELECT *
    INTO v_invoice
  FROM public.sales_invoices
  WHERE id = p_invoice_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0002',
      MESSAGE = 'فاتورة البيع غير موجودة';
  END IF;

  v_reason := COALESCE(
    NULLIF(left(btrim(COALESCE(p_reason, '')), 500), ''),
    'إلغاء فاتورة بيع ' || COALESCE(v_invoice.invoice_number, p_invoice_id::text)
  );

  -- Stable across devices and retries: one cancellation operation per invoice.
  v_operation_hash := md5('sales-invoice-cancel:' || p_invoice_id::text);
  v_operation_id := (
    substr(v_operation_hash, 1, 8) || '-' ||
    substr(v_operation_hash, 9, 4) || '-' ||
    substr(v_operation_hash, 13, 4) || '-' ||
    substr(v_operation_hash, 17, 4) || '-' ||
    substr(v_operation_hash, 21, 12)
  )::uuid;
  v_payload_hash := md5(
    jsonb_build_object('invoice_id', p_invoice_id, 'reason', v_reason)::text
  );

  PERFORM pg_advisory_xact_lock(
    hashtextextended('sales-invoice-cancel:' || p_invoice_id::text, 0)
  );

  SELECT *
    INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = v_operation_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_invoice.company_id
       OR v_existing.operation_type <> 'sales_invoice.cancel'
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: معرّف إلغاء الفاتورة مرتبط ببيانات مختلفة';
    END IF;

    IF v_existing.status = 'completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;

    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'عملية إلغاء الفاتورة قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  IF v_invoice.status = 'cancelled'
     OR v_invoice.cancelled_at IS NOT NULL
     OR v_invoice.cancellation_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'CONFLICT: الفاتورة ملغاة مسبقاً دون سجل عملية مطابق';
  END IF;

  IF COALESCE(v_invoice.is_posted, false) = false
     OR v_invoice.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'لا يمكن استخدام مسار إلغاء الفاتورة المرحلة لفاتورة غير مرحلة';
  END IF;

  SELECT up.company_id, up.role, up.user_type, up.is_active
    INTO v_profile
  FROM public.user_profiles up
  WHERE up.id = v_actor;

  IF NOT FOUND OR COALESCE(v_profile.is_active, false) = false
     OR v_profile.company_id IS DISTINCT FROM v_invoice.company_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'المستخدم غير مخول لإلغاء فاتورة هذه الشركة';
  END IF;

  IF v_invoice.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role, '')) NOT IN ('admin', 'owner')
     AND lower(COALESCE(v_profile.user_type, '')) NOT IN ('admin', 'owner')
     AND NOT EXISTS (
       SELECT 1
       FROM public.user_branches ub
       WHERE ub.user_id = v_actor
         AND ub.company_id = v_invoice.company_id
         AND ub.branch_id = v_invoice.branch_id
         AND lower(COALESCE(ub.access_level, '')) IN ('write', 'admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'ليس للمستخدم صلاحية إلغاء الفواتير في هذا الفرع';
  END IF;

  SELECT je.id, je.company_id, je.branch_id, je.period_id,
         je.cost_center_id, je.party_id, je.date, je.currency_code,
         je.exchange_rate, je.cash_box_id, je.is_posted, je.is_deleted
    INTO v_original
  FROM public.journal_entries je
  WHERE je.id = v_invoice.journal_entry_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_original.company_id IS DISTINCT FROM v_invoice.company_id
     OR COALESCE(v_original.is_posted, false) = false
     OR COALESCE(v_original.is_deleted, false) = true THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'القيد الأصلي غير موجود أو غير صالح للإلغاء';
  END IF;

  v_base_currency := NULLIF(v_invoice.base_currency_code, '');
  IF v_base_currency IS NULL THEN
    SELECT COALESCE(NULLIF(cs.base_currency_code, ''), cur.code, 'YER')
      INTO v_base_currency
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
    WHERE cs.company_id = v_invoice.company_id
    LIMIT 1;
  END IF;
  v_base_currency := COALESCE(v_base_currency, 'YER');

  -- Reversal is posted in the current open fiscal period, never in the
  -- original period if that period has since been closed.
  SELECT fp.id
    INTO v_period_id
  FROM public.fiscal_periods fp
  WHERE fp.company_id = v_invoice.company_id
    AND COALESCE(fp.is_active, false) = true
    AND COALESCE(fp.is_closed, false) = false
    AND current_date BETWEEN fp.start_date AND fp.end_date
  ORDER BY fp.start_date DESC, fp.period_number DESC
  LIMIT 1
  FOR UPDATE;

  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'لا توجد فترة مالية نشطة ومفتوحة تشمل تاريخ الإلغاء الحالي';
  END IF;

  SELECT count(*),
         COALESCE(sum(COALESCE(jd.base_currency_debit,
                               jd.debit * COALESCE(jd.exchange_rate, 1))), 0),
         COALESCE(sum(COALESCE(jd.base_currency_credit,
                               jd.credit * COALESCE(jd.exchange_rate, 1))), 0)
    INTO v_detail_count, v_base_debit, v_base_credit
  FROM public.journal_details jd
  WHERE jd.entry_id = v_original.id;

  IF v_detail_count = 0 OR abs(v_base_debit - v_base_credit) > 0.01 THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'القيد الأصلي فارغ أو غير متوازن بالعملة الأساسية؛ أُلغي الإجراء دون تغيير';
  END IF;

  SELECT jsonb_agg(
           jsonb_build_object(
             'account_id', jd.account_id,
             'debit', COALESCE(jd.base_currency_credit,
                               jd.credit * COALESCE(jd.exchange_rate, 1)),
             'credit', COALESCE(jd.base_currency_debit,
                                jd.debit * COALESCE(jd.exchange_rate, 1)),
             'description', 'عكس: ' || COALESCE(jd.description, 'سطر قيد فاتورة البيع'),
             'party_id', jd.party_id,
             'party_type', jd.party_type,
             'cash_box_id', jd.cash_box_id,
             'currency_code', v_base_currency,
             'exchange_rate', 1
           )
           ORDER BY jd.id
         )
    INTO v_details
  FROM public.journal_details jd
  WHERE jd.entry_id = v_original.id;

  INSERT INTO public.offline_operation_inbox
    (operation_id, company_id, operation_type, payload_hash,
     status, created_by)
  VALUES
    (v_operation_id, v_invoice.company_id, 'sales_invoice.cancel',
     v_payload_hash, 'processing', v_actor);

  -- The journal posting function creates the cash-box reversal from the
  -- preserved cash_box_id detail lines and recalculates the box balance.
  v_journal_result := public.post_journal_entry_v3(
    v_invoice.company_id,
    v_period_id,
    current_date,
    'إلغاء فاتورة بيع ' || COALESCE(v_invoice.invoice_number, ''),
    'CANCEL-' || COALESCE(v_invoice.invoice_number, p_invoice_id::text),
    v_actor,
    'MANUAL',
    v_details,
    v_base_currency,
    1,
    v_original.cash_box_id,
    v_original.cost_center_id,
    v_original.branch_id,
    v_original.party_id,
    'sales-invoice-cancel:' || p_invoice_id::text
  );

  IF COALESCE((v_journal_result->>'success')::boolean, false) = false
     OR NULLIF(v_journal_result->>'entry_id', '') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'فشل إنشاء القيد العكسي لفاتورة البيع';
  END IF;
  v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;

  -- Reverse each original sale movement through the existing stock trigger.
  -- The unique partial index prevents concurrent duplicate reversals.
  FOR v_movement IN
    SELECT sm.*
    FROM public.stock_movements sm
    WHERE sm.reference_type = 'sale'
      AND sm.reference_id = p_invoice_id
    ORDER BY sm.product_id, sm.warehouse_id, sm.id
    FOR UPDATE
  LOOP
    IF v_movement.type <> 'sale_out' THEN
      RAISE EXCEPTION USING ERRCODE = '22023',
        MESSAGE = 'تحتوي الفاتورة على حركة مخزون غير متوقعة؛ أُلغي الإجراء بالكامل';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM public.stock_movements reversal
      WHERE reversal.reverses_movement_id = v_movement.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: توجد حركة عكسية سابقة لإحدى حركات الفاتورة';
    END IF;

    INSERT INTO public.stock_movements (
      company_id, product_id, warehouse_id, type, quantity,
      reference_id, reference_type, unit_cost, unit_price,
      notes, created_by, period_id, branch_id,
      reference_line_id, batch_id, reverses_movement_id, created_at
    ) VALUES (
      v_movement.company_id, v_movement.product_id, v_movement.warehouse_id,
      'reversal_in', v_movement.quantity,
      p_invoice_id, 'sale_cancellation', v_movement.unit_cost, v_movement.unit_price,
      'عكس حركة فاتورة البيع ' || COALESCE(v_invoice.invoice_number, ''),
      v_actor, v_period_id, v_movement.branch_id,
      v_movement.reference_line_id, v_movement.batch_id, v_movement.id, now()
    );
  END LOOP;

  UPDATE public.sales_invoices
  SET status = 'cancelled',
      payment_status = 'cancelled',
      cancelled_at = now(),
      cancelled_by = v_actor,
      cancellation_journal_entry_id = v_reversal_journal_id,
      cancellation_operation_id = v_operation_id,
      cancellation_reason = v_reason,
      updated_at = now()
  WHERE id = p_invoice_id
    AND company_id = v_invoice.company_id;

  -- Reverse the customer statement movement only when the original invoice
  -- actually created one. Keep the reversal idempotent and in base currency.
  IF v_invoice.party_id IS NOT NULL THEN
    SELECT count(*), min(pt.amount)
      INTO v_party_tx_count, v_party_tx_amount
    FROM public.party_transactions pt
    WHERE pt.party_id = v_invoice.party_id
      AND pt.company_id = v_invoice.company_id
      AND pt.reference_id = p_invoice_id
      AND pt.reference_type = 'sales_invoice'
      AND pt.reference_number = v_invoice.invoice_number
      AND pt.type = 'debit'
      AND COALESCE(pt.is_posted, false);

    IF v_party_tx_count > 1 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='توجد حركات مدينة مكررة لفاتورة البيع؛ تعذر عكس كشف العميل بأمان';
    ELSIF v_party_tx_count = 1 THEN
      SELECT count(*) INTO v_party_reversal_count
      FROM public.party_transactions pt
      WHERE pt.party_id = v_invoice.party_id
        AND pt.company_id = v_invoice.company_id
        AND pt.reference_id = p_invoice_id
        AND pt.reference_type = 'sales_invoice'
        AND pt.reference_number = 'CANCEL-' || v_invoice.invoice_number
        AND pt.type = 'credit'
        AND COALESCE(pt.is_posted, false)
        AND abs(pt.amount - v_party_tx_amount) <= 0.01;

      IF v_party_reversal_count = 0 THEN
        INSERT INTO public.party_transactions (
          party_id, reference_id, reference_type, reference_number, amount,
          type, transaction_date, description, is_posted, posted_at, posted_by,
          company_id, created_at, updated_at
        ) VALUES (
          v_invoice.party_id, p_invoice_id, 'sales_invoice',
          'CANCEL-' || v_invoice.invoice_number, v_party_tx_amount,
          'credit', current_date, 'عكس فاتورة بيع ' || v_invoice.invoice_number,
          true, now(), v_actor, v_invoice.company_id, now(), now()
        );
      ELSIF v_party_reversal_count <> 1 THEN
        RAISE EXCEPTION USING ERRCODE='40001',
          MESSAGE='CONFLICT: حركة عكس كشف العميل غير متطابقة';
      END IF;
    END IF;
  END IF;

  v_result := jsonb_build_object(
    'success', true,
    'invoice_id', p_invoice_id,
    'invoice_number', v_invoice.invoice_number,
    'cancellation_journal_entry_id', v_reversal_journal_id,
    'cancellation_operation_id', v_operation_id,
    'cancelled_at', now(),
    'duplicate', false
  );

  UPDATE public.offline_operation_inbox
  SET status = 'completed',
      result = v_result,
      completed_at = now()
  WHERE operation_id = v_operation_id;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_sales_invoice_v1(uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.cancel_sales_invoice_v1(uuid, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.cancel_sales_invoice_v1(uuid, text) TO authenticated;

