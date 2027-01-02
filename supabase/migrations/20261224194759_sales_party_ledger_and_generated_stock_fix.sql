-- Align sales invoice posting/cancellation with party statements and generated stock columns.
CREATE OR REPLACE FUNCTION public.sync_sales_invoice_create_v1(
  p_operation_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid;
  v_profile record;
  v_company_id uuid;
  v_branch_id uuid;
  v_warehouse_id uuid;
  v_party_id uuid;
  v_period_id uuid;
  v_cash_box_id uuid;
  v_cost_center_id uuid;
  v_date date;
  v_due_date date;
  v_currency text;
  v_base_currency text;
  v_rate numeric;
  v_payment_method text;
  v_paid numeric;
  v_subtotal numeric := 0;
  v_discount_percent numeric := 0;
  v_discount numeric := 0;
  v_after_discount numeric := 0;
  v_bonus_percent numeric := 0;
  v_bonus numeric := 0;
  v_after_bonus numeric := 0;
  v_tax_rate numeric := 0;
  v_tax numeric := 0;
  v_total numeric := 0;
  v_remaining numeric := 0;
  v_base_total numeric := 0;
  v_base_discount numeric := 0;
  v_base_bonus numeric := 0;
  v_base_tax numeric := 0;
  v_base_paid numeric := 0;
  v_base_net_sales numeric := 0;
  v_total_cost numeric := 0;
  v_invoice_id uuid;
  v_invoice_number text;
  v_item jsonb;
  v_item_id uuid;
  v_product_id uuid;
  v_quantity numeric;
  v_unit_price numeric;
  v_item_discount_percent numeric;
  v_item_discount numeric;
  v_item_tax_rate numeric;
  v_item_tax numeric;
  v_item_total numeric;
  v_cost numeric;
  v_cost_currency text;
  v_stock record;
  v_available numeric;
  v_customer_account uuid;
  v_sales_account uuid;
  v_discount_account uuid;
  v_bonus_account uuid;
  v_tax_account uuid;
  v_inventory_account uuid;
  v_cogs_account uuid;
  v_payment_account uuid;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_journal_number integer;
  v_payload_hash text;
  v_existing record;
  v_result jsonb;
  v_company record;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'يجب تسجيل الدخول لمزامنة فاتورة البيع';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'بيانات عملية المزامنة غير صالحة';
  END IF;
  IF jsonb_typeof(p_payload->'header') <> 'object'
     OR jsonb_typeof(p_payload->'items') <> 'array' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'رأس الفاتورة أو تفاصيلها غير صالحة';
  END IF;
  IF jsonb_array_length(p_payload->'items') = 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'لا يمكن مزامنة فاتورة دون أصناف';
  END IF;
  IF COALESCE(p_payload->'header'->>'requested_status', 'confirmed') <> 'confirmed' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'هذه العملية ليست فاتورة بيع مؤكدة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('sales-invoice-create:' || p_operation_id::text, 0)
  );

  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;

  IF FOUND THEN
    IF v_existing.operation_type <> 'sales_invoice.create'
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: معرّف العملية مستخدم مسبقاً ببيانات مختلفة';
    END IF;
    IF v_existing.status = 'completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'العملية قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  v_company_id := NULLIF(p_payload->'header'->>'company_id', '')::uuid;
  v_branch_id := NULLIF(p_payload->'header'->>'branch_id', '')::uuid;
  v_warehouse_id := NULLIF(p_payload->'header'->>'warehouse_id', '')::uuid;
  v_party_id := NULLIF(p_payload->'header'->>'party_id', '')::uuid;
  v_period_id := NULLIF(p_payload->'header'->>'period_id', '')::uuid;
  v_cash_box_id := NULLIF(p_payload->'header'->>'cash_box_id', '')::uuid;
  v_cost_center_id := NULLIF(p_payload->'header'->>'cost_center_id', '')::uuid;
  v_date := COALESCE(NULLIF(p_payload->'header'->>'date', '')::date, current_date);
  v_due_date := NULLIF(p_payload->'header'->>'due_date', '')::date;
  v_currency := COALESCE(NULLIF(p_payload->'header'->>'currency', ''), 'YER');
  v_rate := COALESCE(NULLIF(p_payload->'header'->>'exchange_rate', '')::numeric, 1);
  v_payment_method := COALESCE(NULLIF(p_payload->'header'->>'payment_method', ''), 'credit');
  v_paid := COALESCE(NULLIF(p_payload->'header'->>'paid_amount', '')::numeric, 0);
  v_discount_percent := COALESCE(NULLIF(p_payload->'header'->>'discount_percent', '')::numeric, 0);
  v_bonus_percent := COALESCE(NULLIF(p_payload->'header'->>'bonus_percent', '')::numeric, 0);
  v_bonus := COALESCE(NULLIF(p_payload->'header'->>'bonus_amount', '')::numeric, 0);
  v_tax_rate := COALESCE(NULLIF(p_payload->'header'->>'tax_rate', '')::numeric, 0);

  IF v_company_id IS NULL OR v_branch_id IS NULL OR v_warehouse_id IS NULL
     OR v_party_id IS NULL OR v_rate <= 0 OR v_paid < 0
     OR v_discount_percent < 0 OR v_bonus_percent < 0 OR v_tax_rate < 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'حقول الشركة أو الفرع أو المستند أو سعر الصرف غير صالحة';
  END IF;

  SELECT up.company_id, up.role, up.user_type, up.is_active
    INTO v_profile
  FROM public.user_profiles up
  WHERE up.id = v_actor;

  IF NOT FOUND OR COALESCE(v_profile.is_active, false) = false
     OR v_profile.company_id IS DISTINCT FROM v_company_id
     OR NULLIF(p_payload->'header'->>'created_by', '')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'المستخدم غير مخول للعمل على هذه الشركة أو هوية منشئ الفاتورة غير مطابقة';
  END IF;

  SELECT c.email, c.subscription_status, c.trial_ends_at, c.is_active
    INTO v_company
  FROM public.companies c
  WHERE c.id = v_company_id;

  IF NOT FOUND OR COALESCE(v_company.is_active, false) = false THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'الشركة غير موجودة أو غير نشطة';
  END IF;

  IF lower(COALESCE(v_company.email, '')) <> 'alakelalakel341@gmail.com'
     AND NOT EXISTS (
       SELECT 1 FROM public.company_subscriptions cs
       WHERE cs.company_id = v_company_id
         AND cs.status IN ('active', 'trial')
         AND (cs.end_date IS NULL OR cs.end_date > current_date)
     )
     AND NOT (
       v_company.subscription_status = 'trial'
       AND v_company.trial_ends_at > current_date
     ) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SUBSCRIPTION_EXPIRED: اشتراك الشركة غير صالح';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id = v_branch_id AND b.company_id = v_company_id
      AND COALESCE(b.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'الفرع غير نشط أو لا يتبع الشركة';
  END IF;

  IF lower(COALESCE(v_profile.role, '')) NOT IN ('admin', 'owner')
     AND lower(COALESCE(v_profile.user_type, '')) NOT IN ('admin', 'owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id = v_actor AND ub.company_id = v_company_id
         AND ub.branch_id = v_branch_id
         AND lower(COALESCE(ub.access_level, '')) IN ('write', 'admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'ليس للمستخدم صلاحية إنشاء فاتورة في هذا الفرع';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.warehouses w
    WHERE w.id = v_warehouse_id AND w.company_id = v_company_id
      AND (w.branch_id IS NULL OR w.branch_id = v_branch_id)
      AND COALESCE(w.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'المستودع غير صالح لهذا الفرع';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.parties p
    WHERE p.id = v_party_id AND p.company_id = v_company_id
      AND (p.party_type = 'customer' OR 'customer' = ANY(COALESCE(p.roles, ARRAY[]::text[])))
      AND COALESCE(p.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'العميل غير صالح لهذه الشركة';
  END IF;

  IF v_period_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id = v_period_id AND fp.company_id = v_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND v_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FISCAL_PERIOD_CLOSED: الفترة المالية مغلقة أو لا تشمل تاريخ الفاتورة';
  END IF;

  IF v_cost_center_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cost_centers cc
    WHERE cc.id = v_cost_center_id AND cc.company_id = v_company_id
      AND COALESCE(cc.is_active, false) = true
      AND COALESCE(cc.is_deleted, false) = false
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'مركز التكلفة غير صالح';
  END IF;

  SELECT COALESCE(
           NULLIF(cs.base_currency_code, ''),
           cur.code,
           'YER'
         )
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
  WHERE cs.company_id = v_company_id
  LIMIT 1;
  v_base_currency := COALESCE(v_base_currency, 'YER');

  IF NULLIF(p_payload->'header'->>'base_currency_code', '') IS DISTINCT FROM v_base_currency THEN
    RAISE EXCEPTION USING ERRCODE = '40001',
      MESSAGE = 'CONFLICT: العملة الأساسية المحفوظة لا تطابق إعدادات الشركة';
  END IF;
  IF v_currency = v_base_currency AND abs(v_rate - 1) > 0.000001 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'سعر صرف العملة الأساسية يجب أن يساوي واحداً';
  END IF;

  IF v_payment_method NOT IN ('cash', 'bank', 'credit') THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'طريقة الدفع غير مدعومة في المزامنة الذرية';
  END IF;

  IF v_payment_method = 'cash' AND v_paid > 0 THEN
    IF v_cash_box_id IS NULL THEN
      SELECT cb.id INTO v_cash_box_id
      FROM public.cash_boxes cb
      WHERE cb.company_id = v_company_id
        AND (cb.branch_id IS NULL OR cb.branch_id = v_branch_id)
        AND COALESCE(cb.is_active, false) = true
        AND COALESCE(cb.is_closed, false) = false
        AND COALESCE(cb.is_deleted, false) = false
      ORDER BY COALESCE(cb.is_default, false) DESC, cb.created_at ASC
      LIMIT 1;
    END IF;
    IF v_cash_box_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.cash_boxes cb
      WHERE cb.id = v_cash_box_id AND cb.company_id = v_company_id
        AND (cb.branch_id IS NULL OR cb.branch_id = v_branch_id)
        AND COALESCE(cb.is_active, false) = true
        AND COALESCE(cb.is_closed, false) = false
        AND COALESCE(cb.is_deleted, false) = false
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'لا يوجد صندوق نقدي نشط صالح لهذه الفاتورة';
    END IF;
  ELSIF v_cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id = v_cash_box_id AND cb.company_id = v_company_id
      AND (cb.branch_id IS NULL OR cb.branch_id = v_branch_id)
      AND COALESCE(cb.is_active, false) = true
      AND COALESCE(cb.is_closed, false) = false
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'الصندوق المحدد غير صالح';
  END IF;

  -- Recompute invoice totals on the server; never trust client totals.
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items')
  LOOP
    v_quantity := COALESCE(NULLIF(v_item->>'quantity', '')::numeric, 0);
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price', '')::numeric, 0);
    v_item_discount_percent := COALESCE(NULLIF(v_item->>'discount_percent', '')::numeric, 0);
    v_item_tax_rate := COALESCE(NULLIF(v_item->>'tax_rate', '')::numeric, v_tax_rate);
    IF v_quantity <= 0 OR v_unit_price < 0 OR v_item_discount_percent < 0 OR v_item_tax_rate < 0 THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'كمية أو سعر أو ضريبة أحد الأصناف غير صالح';
    END IF;
    v_subtotal := v_subtotal + (v_quantity * v_unit_price);

    v_product_id := NULLIF(v_item->>'product_id', '')::uuid;
    IF v_product_id IS NOT NULL THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.products p
        WHERE p.id = v_product_id AND p.company_id = v_company_id
          AND COALESCE(p.is_active, false) = true
          AND (p.branch_id IS NULL OR p.branch_id = v_branch_id)
      ) THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'أحد الأصناف غير نشط أو لا يتبع الشركة/الفرع';
      END IF;
      v_cost := NULLIF(v_item->>'cost_per_unit_base', '')::numeric;
      v_cost_currency := NULLIF(v_item->>'cost_currency_code', '');
      IF v_cost IS NULL OR v_cost < 0 OR v_cost_currency IS DISTINCT FROM v_base_currency THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'تكلفة الشراء التاريخية أو عملتها مفقودة/غير متوافقة';
      END IF;
      v_total_cost := v_total_cost + (v_cost * v_quantity);
    END IF;
  END LOOP;

  v_discount := v_subtotal * (v_discount_percent / 100);
  v_after_discount := v_subtotal - v_discount;
  IF v_bonus <= 0 THEN
    v_bonus := v_after_discount * (v_bonus_percent / 100);
  END IF;
  IF v_bonus < 0 OR v_bonus > v_after_discount THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'قيمة البونص تتجاوز صافي الفاتورة';
  END IF;
  v_after_bonus := v_after_discount - v_bonus;
  v_tax := v_after_bonus * (v_tax_rate / 100);
  v_total := v_after_bonus + v_tax;
  IF v_paid > v_total + 0.01 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'المبلغ المدفوع أكبر من إجمالي الفاتورة';
  END IF;
  v_remaining := v_total - v_paid;

  IF abs(v_subtotal - COALESCE(NULLIF(p_payload->'header'->>'subtotal', '')::numeric, 0)) > 0.02
     OR abs(v_total - COALESCE(NULLIF(p_payload->'header'->>'total_amount', '')::numeric, 0)) > 0.02
     OR abs(v_tax - COALESCE(NULLIF(p_payload->'header'->>'tax_amount', '')::numeric, 0)) > 0.02
     OR abs(v_discount - COALESCE(NULLIF(p_payload->'header'->>'discount_amount', '')::numeric, 0)) > 0.02
     OR abs(v_bonus - COALESCE(NULLIF(p_payload->'header'->>'bonus_amount', '')::numeric, 0)) > 0.02 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'إجماليات الفاتورة لا تطابق إعادة الاحتساب على الخادم';
  END IF;

  -- Lock stock rows in a stable order before any movement is inserted.
  FOR v_stock IN
    SELECT (value->>'product_id')::uuid AS product_id,
           SUM((value->>'quantity')::numeric) AS quantity
    FROM jsonb_array_elements(p_payload->'items')
    WHERE NULLIF(value->>'product_id', '') IS NOT NULL
    GROUP BY (value->>'product_id')::uuid
    ORDER BY (value->>'product_id')::uuid
  LOOP
    INSERT INTO public.product_stock
      (company_id, product_id, warehouse_id, quantity, updated_at)
    VALUES
      (v_company_id, v_stock.product_id, v_warehouse_id, 0, now())
    ON CONFLICT (company_id, product_id, warehouse_id) DO NOTHING;

    SELECT COALESCE(ps.quantity, 0) INTO v_available
    FROM public.product_stock ps
    WHERE ps.company_id = v_company_id
      AND ps.product_id = v_stock.product_id
      AND ps.warehouse_id = v_warehouse_id
    FOR UPDATE;

    IF v_available < v_stock.quantity THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001',
        MESSAGE = format('INSUFFICIENT_STOCK: المنتج %s، المتاح %s والمطلوب %s',
          v_stock.product_id, v_available, v_stock.quantity);
    END IF;
  END LOOP;

  INSERT INTO public.offline_operation_inbox
    (operation_id, company_id, operation_type, payload_hash, status, created_by)
  VALUES
    (p_operation_id, v_company_id, 'sales_invoice.create', v_payload_hash, 'processing', v_actor);

  INSERT INTO public.sales_invoices (
    company_id, invoice_number, date, due_date, customer_id, party_id,
    branch_id, warehouse_id, subtotal, discount_amount, discount_percent,
    bonus_amount, bonus_percent, tax_amount, tax_rate, total_amount,
    paid_amount, remaining_amount, currency, currency_code, exchange_rate,
    exchange_rate_snapshot, base_currency_code, original_currency_code,
    original_amount, base_currency_amount, status, payment_status,
    payment_method, notes, created_by, period_id, cash_box_id,
    cost_center_id, is_posted, posted_by
  ) VALUES (
    v_company_id, NULL, v_date, v_due_date,
    (SELECT p.customer_id FROM public.parties p WHERE p.id = v_party_id),
    v_party_id, v_branch_id, v_warehouse_id,
    v_subtotal, v_discount, v_discount_percent,
    v_bonus, CASE WHEN v_after_discount > 0 THEN (v_bonus / v_after_discount) * 100 ELSE 0 END,
    v_tax, v_tax_rate, v_total, v_paid, v_remaining,
    v_currency, v_currency, v_rate, v_rate, v_base_currency,
    v_currency, v_total, v_total / v_rate,
    'confirmed',
    CASE WHEN v_paid >= v_total - 0.01 THEN 'paid'
         WHEN v_paid > 0 THEN 'partial' ELSE 'unpaid' END,
    v_payment_method,
    NULLIF(p_payload->'header'->>'notes', ''),
    v_actor, v_period_id, v_cash_box_id, v_cost_center_id, false, NULL
  )
  RETURNING id, invoice_number INTO v_invoice_id, v_invoice_number;

  -- Persist each line and its cost snapshot, then let the stock trigger apply its movement.
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items')
  LOOP
    v_quantity := (v_item->>'quantity')::numeric;
    v_unit_price := (v_item->>'unit_price')::numeric;
    v_item_discount_percent := COALESCE(NULLIF(v_item->>'discount_percent', '')::numeric, 0);
    v_item_discount := (v_quantity * v_unit_price) * (v_item_discount_percent / 100);
    v_item_tax_rate := COALESCE(NULLIF(v_item->>'tax_rate', '')::numeric, v_tax_rate);
    v_item_tax := ((v_quantity * v_unit_price) - v_item_discount) * (v_item_tax_rate / 100);
    v_item_total := (v_quantity * v_unit_price) - v_item_discount + v_item_tax;
    v_product_id := NULLIF(v_item->>'product_id', '')::uuid;
    v_cost := NULLIF(v_item->>'cost_per_unit_base', '')::numeric;
    v_cost_currency := NULLIF(v_item->>'cost_currency_code', '');

    INSERT INTO public.sales_invoice_items (
      invoice_id, product_id, product_name, quantity, unit_price,
      discount_percent, discount_amount, tax_rate, tax_amount, total,
      created_at, expiry_date, cost_per_unit_base, cost_currency_code,
      company_id, branch_id, warehouse_id, period_id
    ) VALUES (
      v_invoice_id, v_product_id, NULLIF(v_item->>'product_name', ''),
      v_quantity, v_unit_price, v_item_discount_percent, v_item_discount,
      v_item_tax_rate, v_item_tax, v_item_total,
      now(), NULLIF(v_item->>'expiry_date', '')::date,
      v_cost, v_cost_currency, v_company_id, v_branch_id, v_warehouse_id, v_period_id
    )
    RETURNING id INTO v_item_id;

    IF v_product_id IS NOT NULL THEN
      INSERT INTO public.stock_movements (
        company_id, product_id, warehouse_id, type, quantity, unit_cost,
        reference_type, reference_id, reference_line_id, notes,
        created_by, period_id, branch_id, created_at
      ) VALUES (
        v_company_id, v_product_id, v_warehouse_id, 'sale_out', v_quantity,
        v_cost, 'sale', v_invoice_id, v_item_id,
        'Sale invoice ' || v_invoice_number,
        v_actor, v_period_id, v_branch_id, now()
      );
    END IF;
  END LOOP;

  v_base_total := v_total / v_rate;
  v_base_discount := v_discount / v_rate;
  v_base_bonus := v_bonus / v_rate;
  v_base_tax := v_tax / v_rate;
  v_base_paid := v_paid / v_rate;
  v_base_net_sales := v_base_total - v_base_tax + v_base_discount + v_base_bonus;
  v_total_cost := round(v_total_cost, 2);

  SELECT id INTO v_customer_account FROM public.chart_of_accounts
  WHERE company_id = v_company_id AND code = '1300'
    AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
  LIMIT 1;
  SELECT id INTO v_sales_account FROM public.chart_of_accounts
  WHERE company_id = v_company_id AND code = '4000'
    AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
  LIMIT 1;
  IF v_customer_account IS NULL OR v_sales_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب العملاء أو المبيعات غير مهيأ';
  END IF;

  IF v_discount > 0 THEN
    SELECT id INTO v_discount_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '4020'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
    IF v_discount_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب خصومات المبيعات 4020 غير مهيأ';
    END IF;
  END IF;
  IF v_bonus > 0 THEN
    SELECT id INTO v_bonus_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '4030'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
    IF v_bonus_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب بونص المبيعات 4030 غير مهيأ';
    END IF;
  END IF;
  IF v_tax > 0 THEN
    SELECT id INTO v_tax_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '2140'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
    IF v_tax_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب ضريبة المبيعات 2140 غير مهيأ';
    END IF;
  END IF;
  IF v_total_cost > 0 THEN
    SELECT id INTO v_inventory_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '1200'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
    SELECT id INTO v_cogs_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '5000'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
    IF v_inventory_account IS NULL OR v_cogs_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب المخزون 1200 أو تكلفة المبيعات 5000 غير مهيأ';
    END IF;
  END IF;

  IF v_paid > 0 AND v_payment_method = 'cash' THEN
    SELECT cb.account_id INTO v_payment_account
    FROM public.cash_boxes cb
    WHERE cb.id = v_cash_box_id AND cb.company_id = v_company_id;
    IF v_payment_account IS NULL THEN
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
      WHERE company_id = v_company_id AND code = '1100'
        AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
      LIMIT 1;
    END IF;
  ELSIF v_paid > 0 AND v_payment_method = 'bank' THEN
    SELECT id INTO v_payment_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '1110'
      AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
    LIMIT 1;
  END IF;
  IF v_paid > 0 AND v_payment_account IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.chart_of_accounts a
       WHERE a.id = v_payment_account AND a.company_id = v_company_id
         AND COALESCE(a.is_active, false) = true
         AND COALESCE(a.is_postable, false) = true
     ) THEN
    v_payment_account := NULL;
    IF v_payment_method = 'cash' THEN
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
      WHERE company_id = v_company_id AND code = '1100'
        AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true
      LIMIT 1;
    END IF;
  END IF;
  IF v_paid > 0 AND v_payment_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب الصندوق أو البنك غير مهيأ';
  END IF;

  -- Build journal details entirely in base currency; p_exchange_rate is exactly 1.
  v_journal_result := public.post_journal_entry_v3(
    v_company_id,
    v_period_id,
    v_date,
    'ترحيل فاتورة بيع ' || v_invoice_number,
    v_invoice_number,
    v_actor,
    'MANUAL',
    (
      SELECT jsonb_agg(detail) FROM (
        SELECT jsonb_build_object(
          'account_id', v_customer_account, 'debit', v_base_total, 'credit', 0,
          'description', 'ذمم العميل - ' || v_invoice_number,
          'party_id', v_party_id, 'party_type', 'customer',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) AS detail
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_sales_account, 'debit', 0, 'credit', v_base_net_sales,
          'description', 'إيرادات المبيعات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        )
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_discount_account, 'debit', v_base_discount, 'credit', 0,
          'description', 'خصومات المبيعات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_discount > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_bonus_account, 'debit', v_base_bonus, 'credit', 0,
          'description', 'بونص المبيعات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_bonus > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_tax_account, 'debit', 0, 'credit', v_base_tax,
          'description', 'ضريبة المبيعات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_tax > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_cogs_account, 'debit', v_total_cost, 'credit', 0,
          'description', 'تكلفة البضاعة المباعة',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_total_cost > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_inventory_account, 'debit', 0, 'credit', v_total_cost,
          'description', 'تخفيض المخزون',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_total_cost > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_customer_account, 'debit', 0, 'credit', v_base_paid,
          'description', 'تسوية ذمم فاتورة ' || v_invoice_number,
          'party_id', v_party_id, 'party_type', 'customer',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_paid > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_payment_account, 'debit', v_base_paid, 'credit', 0,
          'description', 'تحصيل فاتورة ' || v_invoice_number,
          'cash_box_id', CASE WHEN v_payment_method = 'cash' THEN v_cash_box_id::text ELSE NULL END,
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_paid > 0
      ) journal_lines
    ),
    v_base_currency,
    1,
    v_cash_box_id,
    v_cost_center_id,
    v_branch_id,
    v_party_id,
    'sales-invoice:' || p_operation_id::text
  );

  IF COALESCE((v_journal_result->>'success')::boolean, false) = false THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'فشل إنشاء القيد المحاسبي';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;
  v_journal_number := NULLIF(v_journal_result->>'entry_number', '')::integer;

  -- Keep the customer statement synchronized with the outstanding receivable.
  -- The journal remains the source of truth for the balance; this row supplies
  -- the invoice-level transaction history used by party statement screens.
  IF v_remaining > 0 AND v_party_id IS NOT NULL THEN
    INSERT INTO public.party_transactions (
      party_id, reference_id, reference_type, reference_number, amount,
      type, transaction_date, description, is_posted, posted_at, posted_by,
      company_id, created_at, updated_at
    ) VALUES (
      v_party_id, v_invoice_id, 'sales_invoice', v_invoice_number,
      round(v_remaining / v_rate, 2), 'debit', v_date,
      'فاتورة بيع رقم ' || v_invoice_number,
      true, now(), v_actor, v_company_id, now(), now()
    );
  END IF;

  UPDATE public.sales_invoices
  SET is_posted = true,
      journal_entry_id = v_journal_id,
      posted_at = now(),
      posted_by = v_actor,
      posting_error = NULL,
      updated_at = now()
  WHERE id = v_invoice_id AND company_id = v_company_id;

  v_result := jsonb_build_object(
    'success', true,
    'document_id', v_invoice_id,
    'document_number', v_invoice_number,
    'invoice_id', v_invoice_id,
    'invoice_number', v_invoice_number,
    'journal_entry_id', v_journal_id,
    'journal_entry_number', v_journal_number,
    'duplicate', false
  );

  UPDATE public.offline_operation_inbox
  SET status = 'completed', result = v_result, completed_at = now()
  WHERE operation_id = p_operation_id;

  RETURN v_result;
END;
$function$;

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
