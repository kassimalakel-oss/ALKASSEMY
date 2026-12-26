ALTER TABLE public.sales_invoices
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

CREATE UNIQUE INDEX IF NOT EXISTS sales_invoices_cancellation_operation_id_uidx
  ON public.sales_invoices (cancellation_operation_id)
  WHERE cancellation_operation_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS stock_movements_one_reversal_per_movement_uidx
  ON public.stock_movements (reverses_movement_id)
  WHERE reverses_movement_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.cancel_sales_invoice_v1(
  p_operation_id uuid,
  p_invoice_id uuid,
  p_reason text DEFAULT NULL
)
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
  v_existing record;
  v_movement record;
  v_direction text;
  v_reversal_type text;
  v_details jsonb;
  v_journal_result jsonb;
  v_reversal_journal_id uuid;
  v_reversal_journal_number integer;
  v_payload_hash text;
  v_result jsonb;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501',
      MESSAGE = 'يجب تسجيل الدخول لإلغاء فاتورة البيع';
  END IF;

  IF p_operation_id IS NULL OR p_invoice_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'معرّف عملية الإلغاء والفاتورة مطلوبان';
  END IF;

  SELECT * INTO v_invoice
  FROM public.sales_invoices
  WHERE id = p_invoice_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0002',
      MESSAGE = 'فاتورة البيع غير موجودة';
  END IF;

  SELECT company_id, role, user_type, is_active
    INTO v_profile
  FROM public.user_profiles
  WHERE id = v_actor;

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
      MESSAGE = 'ليس للمستخدم صلاحية الإلغاء في فرع الفاتورة';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('sales-invoice-cancel:' || p_operation_id::text, 0)
  );

  v_payload_hash := md5(
    jsonb_build_object('invoice_id', p_invoice_id, 'reason', COALESCE(p_reason, ''))::text
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.operation_type <> 'sales_invoice.cancel'
       OR v_existing.company_id IS DISTINCT FROM v_invoice.company_id
       OR v_existing.payload_hash <> v_payload_hash
       OR v_existing.created_by <> v_actor THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: معرّف العملية مستخدم مسبقاً ببيانات أو هوية مختلفة';
    END IF;

    IF v_existing.status = 'completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;

    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'عملية الإلغاء قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  IF v_invoice.status = 'cancelled'
     OR v_invoice.cancellation_operation_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'فاتورة البيع ملغاة مسبقاً';
  END IF;

  IF COALESCE(v_invoice.is_posted, false) = false
     OR v_invoice.journal_entry_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'لا يمكن إلغاء فاتورة غير مرحلة عبر مسار الإلغاء المحاسبي';
  END IF;

  SELECT * INTO v_original
  FROM public.journal_entries
  WHERE id = v_invoice.journal_entry_id
    AND company_id = v_invoice.company_id
    AND is_posted = true
    AND is_deleted = false
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'القيد الأصلي غير موجود أو غير مرحّل أو محذوف';
  END IF;

  SELECT id INTO v_period_id
  FROM public.fiscal_periods
  WHERE company_id = v_invoice.company_id
    AND is_active = true
    AND is_closed = false
    AND deleted_at IS NULL
    AND current_date BETWEEN start_date AND end_date
  ORDER BY start_date DESC
  LIMIT 1
  FOR UPDATE;

  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'لا توجد فترة مالية مفتوحة تشمل تاريخ اليوم؛ لا يمكن إنشاء قيد الإلغاء';
  END IF;

  INSERT INTO public.offline_operation_inbox (
    operation_id, company_id, operation_type, payload_hash,
    status, created_by, created_at
  ) VALUES (
    p_operation_id, v_invoice.company_id, 'sales_invoice.cancel',
    v_payload_hash, 'processing', v_actor, now()
  );

  SELECT jsonb_agg(
    jsonb_build_object(
      'account_id', jd.account_id,
      'debit', COALESCE(jd.credit, 0),
      'credit', COALESCE(jd.debit, 0),
      'description', 'عكس: ' || COALESCE(jd.description, v_original.description),
      'cash_box_id', jd.cash_box_id,
      'party_id', jd.party_id,
      'party_type', jd.party_type,
      'currency_code', COALESCE(jd.currency_code, v_original.currency_code, 'YER'),
      'exchange_rate', COALESCE(jd.exchange_rate, v_original.exchange_rate, 1)
    ) ORDER BY jd.id
  )
  INTO v_details
  FROM public.journal_details jd
  WHERE jd.entry_id = v_original.id;

  IF v_details IS NULL OR jsonb_array_length(v_details) = 0 THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'القيد الأصلي لا يحتوي على تفاصيل قابلة للعكس';
  END IF;

  v_journal_result := public.post_journal_entry_v3(
    v_invoice.company_id,
    v_period_id,
    current_date,
    'قيد عكسي لإلغاء فاتورة بيع ' || COALESCE(v_invoice.invoice_number, v_invoice.id::text),
    'إلغاء فاتورة بيع ' || COALESCE(v_invoice.invoice_number, v_invoice.id::text),
    v_actor,
    'REVERSAL',
    v_details,
    COALESCE(v_original.currency_code, 'YER'),
    COALESCE(v_original.exchange_rate, 1),
    v_invoice.cash_box_id,
    v_invoice.cost_center_id,
    v_invoice.branch_id,
    v_invoice.party_id,
    'sales-invoice-cancel:' || p_operation_id::text
  );

  IF COALESCE((v_journal_result->>'success')::boolean, false) = false
     OR NULLIF(v_journal_result->>'entry_id', '') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = 'فشل إنشاء القيد العكسي لفاتورة البيع';
  END IF;

  v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;
  v_reversal_journal_number := NULLIF(v_journal_result->>'entry_number', '')::integer;

  FOR v_movement IN
    SELECT sm.*
    FROM public.stock_movements sm
    WHERE sm.company_id = v_invoice.company_id
      AND sm.reference_type = 'sale'
      AND sm.reference_id = p_invoice_id
    ORDER BY sm.id
    FOR UPDATE
  LOOP
    SELECT mtd.direction INTO v_direction
    FROM public.movement_type_direction mtd
    WHERE mtd.type = v_movement.type;

    IF v_direction IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001',
        MESSAGE = 'تعذر تحديد اتجاه حركة مخزون أصلية؛ أُلغي التنفيذ بالكامل';
    END IF;

    v_reversal_type := CASE
      WHEN v_direction = 'out' THEN 'reversal_in'
      ELSE 'reversal_out'
    END;

    IF NOT EXISTS (
      SELECT 1
      FROM public.movement_type_direction mtd
      WHERE mtd.type = v_reversal_type
        AND mtd.direction = CASE WHEN v_direction = 'out' THEN 'in' ELSE 'out' END
    ) THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001',
        MESSAGE = 'نوع حركة المخزون العكسية غير مهيأ';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM public.stock_movements existing_reversal
      WHERE existing_reversal.reverses_movement_id = v_movement.id
    ) THEN
      INSERT INTO public.stock_movements (
        company_id, product_id, warehouse_id, type, quantity,
        reference_id, reference_type, created_at, movement_number,
        unit_cost, unit_price, notes, created_by, movement_type,
        period_id, cash_box_id, branch_id, reference_line_id,
        batch_id, reverses_movement_id
      ) VALUES (
        v_movement.company_id, v_movement.product_id, v_movement.warehouse_id,
        v_reversal_type, v_movement.quantity,
        p_invoice_id, 'sales_invoice_cancellation', now(),
        'REV-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 20)),
        v_movement.unit_cost, v_movement.unit_price,
        'عكس حركة مخزون فاتورة بيع ' || COALESCE(v_invoice.invoice_number, p_invoice_id::text),
        v_actor, v_reversal_type, v_period_id, v_movement.cash_box_id,
        v_movement.branch_id, v_movement.reference_line_id,
        v_movement.batch_id, v_movement.id
      );
    END IF;
  END LOOP;

  UPDATE public.sales_invoices
  SET status = 'cancelled',
      payment_status = 'cancelled',
      cancellation_operation_id = p_operation_id,
      cancellation_journal_entry_id = v_reversal_journal_id,
      cancelled_at = now(),
      cancelled_by = v_actor,
      cancellation_reason = NULLIF(btrim(p_reason), ''),
      updated_at = now()
  WHERE id = p_invoice_id
    AND company_id = v_invoice.company_id
    AND cancellation_operation_id IS NULL;

  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'تغيرت حالة الفاتورة أثناء الإلغاء؛ أعد المحاولة';
  END IF;

  v_result := jsonb_build_object(
    'success', true,
    'invoice_id', p_invoice_id,
    'invoice_number', v_invoice.invoice_number,
    'original_journal_entry_id', v_original.id,
    'reversal_journal_entry_id', v_reversal_journal_id,
    'reversal_journal_entry_number', v_reversal_journal_number,
    'period_id', v_period_id,
    'duplicate', false
  );

  UPDATE public.offline_operation_inbox
  SET status = 'completed',
      result = v_result,
      completed_at = now()
  WHERE operation_id = p_operation_id;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.cancel_sales_invoice_v1(uuid, uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.cancel_sales_invoice_v1(uuid, uuid, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.cancel_sales_invoice_v1(uuid, uuid, text) TO authenticated;

