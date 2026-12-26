-- Atomic offline purchase invoice acceptance.
-- No existing table policies or RLS settings are changed by this migration.
CREATE OR REPLACE FUNCTION public.sync_purchase_invoice_create_v1(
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
  v_bonus_percent numeric := 0;
  v_bonus numeric := 0;
  v_tax_rate numeric := 0;
  v_tax numeric := 0;
  v_total numeric := 0;
  v_remaining numeric := 0;
  v_base_total numeric := 0;
  v_base_subtotal numeric := 0;
  v_base_discount numeric := 0;
  v_base_bonus numeric := 0;
  v_base_tax numeric := 0;
  v_base_paid numeric := 0;
  v_purchase_id uuid;
  v_purchase_number text;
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
  v_item_subtotal numeric;
  v_inventory_account uuid;
  v_supplier_account uuid;
  v_vat_account uuid;
  v_bonus_account uuid;
  v_discount_account uuid;
  v_payment_account uuid;
  v_journal_result jsonb;
  v_journal_id uuid;
  v_journal_number integer;
  v_payload_hash text;
  v_existing record;
  v_result jsonb;
  v_company record;
  v_cash_box_account uuid;
BEGIN
  v_actor := auth.uid();
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'يجب تسجيل الدخول لمزامنة فاتورة الشراء';
  END IF;
  IF p_operation_id IS NULL OR p_payload IS NULL
     OR jsonb_typeof(p_payload) <> 'object'
     OR jsonb_typeof(p_payload->'header') <> 'object'
     OR jsonb_typeof(p_payload->'items') <> 'array'
     OR jsonb_array_length(p_payload->'items') = 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'رأس فاتورة الشراء أو تفاصيلها غير صالحة';
  END IF;
  IF COALESCE(p_payload->'header'->>'requested_status', 'confirmed') <> 'confirmed' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'هذه العملية ليست فاتورة شراء مؤكدة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(
    hashtextextended('purchase-invoice-create:' || p_operation_id::text, 0)
  );
  SELECT * INTO v_existing
  FROM public.offline_operation_inbox
  WHERE operation_id = p_operation_id
  FOR UPDATE;
  IF FOUND THEN
    IF v_existing.operation_type <> 'purchase_invoice.create'
       OR v_existing.payload_hash <> v_payload_hash THEN
      RAISE EXCEPTION USING ERRCODE = '40001',
        MESSAGE = 'CONFLICT: معرّف العملية مستخدم مسبقاً ببيانات مختلفة';
    END IF;
    IF v_existing.status = 'completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result, '{duplicate}', 'true'::jsonb, true);
    END IF;
    RAISE EXCEPTION USING ERRCODE = '40001', MESSAGE = 'العملية قيد المعالجة؛ أعد المحاولة لاحقاً';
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
     OR v_discount_percent < 0 OR v_bonus_percent < 0 OR v_bonus < 0 OR v_tax_rate < 0
     OR v_payment_method NOT IN ('cash', 'bank', 'credit') THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'حقول فاتورة الشراء أو طريقة الدفع أو سعر الصرف غير صالحة';
  END IF;
  IF v_paid > 0 AND v_payment_method = 'credit' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'الدفعة الجزئية تتطلب تحديد طريقة دفع نقدية أو بنكية';
  END IF;
  IF v_payment_method = 'cash' AND v_paid > 0 AND v_cash_box_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'يجب تحديد الصندوق للدفعة النقدية';
  END IF;

  SELECT up.company_id, up.role, up.user_type, up.is_active
    INTO v_profile
  FROM public.user_profiles up WHERE up.id = v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active, false) = false
     OR v_profile.company_id IS DISTINCT FROM v_company_id
     OR NULLIF(p_payload->'header'->>'created_by', '')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'المستخدم غير مخول لهذه الشركة أو هوية منشئ الفاتورة غير مطابقة';
  END IF;

  SELECT c.email, c.subscription_status, c.trial_ends_at, c.is_active
    INTO v_company FROM public.companies c WHERE c.id = v_company_id;
  IF NOT FOUND OR COALESCE(v_company.is_active, false) = false THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'الشركة غير موجودة أو غير نشطة';
  END IF;
  IF lower(COALESCE(v_company.email, '')) <> 'alakelalakel341@gmail.com'
     AND NOT EXISTS (
       SELECT 1 FROM public.company_subscriptions cs
       WHERE cs.company_id = v_company_id AND cs.status IN ('active', 'trial')
         AND (cs.end_date IS NULL OR cs.end_date > current_date)
     )
     AND NOT (v_company.subscription_status = 'trial' AND v_company.trial_ends_at > current_date) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'SUBSCRIPTION_EXPIRED: اشتراك الشركة غير صالح';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.company_branches b
    WHERE b.id = v_branch_id AND b.company_id = v_company_id AND COALESCE(b.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'الفرع غير نشط أو لا يتبع الشركة';
  END IF;
  IF lower(COALESCE(v_profile.role, '')) NOT IN ('admin', 'owner')
     AND lower(COALESCE(v_profile.user_type, '')) NOT IN ('admin', 'owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
       WHERE ub.user_id = v_actor AND ub.company_id = v_company_id AND ub.branch_id = v_branch_id
         AND lower(COALESCE(ub.access_level, '')) IN ('write', 'admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'ليس للمستخدم صلاحية إنشاء فاتورة في هذا الفرع';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.warehouses w
    WHERE w.id = v_warehouse_id AND w.company_id = v_company_id
      AND (w.branch_id IS NULL OR w.branch_id = v_branch_id) AND COALESCE(w.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'المستودع غير صالح لهذا الفرع';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.parties p
    WHERE p.id = v_party_id AND p.company_id = v_company_id
      AND (p.party_type = 'supplier' OR 'supplier' = ANY(COALESCE(p.roles, ARRAY[]::text[])))
      AND COALESCE(p.is_active, false) = true
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'المورد غير صالح لهذه الشركة';
  END IF;
  IF v_period_id IS NULL THEN
    SELECT fp.id INTO v_period_id
    FROM public.fiscal_periods fp
    WHERE fp.company_id = v_company_id
      AND COALESCE(fp.is_active, false) = true
      AND COALESCE(fp.is_closed, false) = false
      AND v_date BETWEEN fp.start_date AND fp.end_date
    ORDER BY fp.period_number DESC
    LIMIT 1;
  END IF;
  IF v_period_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.fiscal_periods fp
    WHERE fp.id = v_period_id AND fp.company_id = v_company_id
      AND COALESCE(fp.is_active, false) = true AND COALESCE(fp.is_closed, false) = false
      AND v_date BETWEEN fp.start_date AND fp.end_date
  ) THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'FISCAL_PERIOD_CLOSED: الفترة المالية مغلقة أو لا تشمل تاريخ الفاتورة';
  END IF;
  IF v_cost_center_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cost_centers cc
    WHERE cc.id = v_cost_center_id AND cc.company_id = v_company_id
      AND COALESCE(cc.is_active, false) = true AND COALESCE(cc.is_deleted, false) = false
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'مركز التكلفة غير صالح';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code, ''), cur.code, 'YER')
    INTO v_base_currency
  FROM public.company_settings cs
  LEFT JOIN public.currencies cur ON cur.id = cs.base_currency_id
  WHERE cs.company_id = v_company_id LIMIT 1;
  v_base_currency := COALESCE(v_base_currency, 'YER');
  IF NULLIF(p_payload->'header'->>'base_currency_code', '') IS DISTINCT FROM v_base_currency THEN
    RAISE EXCEPTION USING ERRCODE = '40001', MESSAGE = 'CONFLICT: العملة الأساسية المحفوظة لا تطابق إعدادات الشركة';
  END IF;
  IF v_currency = v_base_currency AND abs(v_rate - 1) > 0.000001 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'سعر صرف العملة الأساسية يجب أن يساوي واحداً';
  END IF;

  IF v_cash_box_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.cash_boxes cb
    WHERE cb.id = v_cash_box_id AND cb.company_id = v_company_id
      AND (cb.branch_id IS NULL OR cb.branch_id = v_branch_id)
      AND COALESCE(cb.is_active, false) = true AND COALESCE(cb.is_closed, false) = false
      AND COALESCE(cb.is_deleted, false) = false
  ) THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'الصندوق المحدد غير صالح';
  END IF;

  -- Recalculate totals on the server from the line payload; do not trust totals sent by the client.
  FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->'items')
  LOOP
    v_quantity := COALESCE(NULLIF(v_item->>'quantity', '')::numeric, 0);
    v_unit_price := COALESCE(NULLIF(v_item->>'unit_price', '')::numeric, 0);
    v_item_discount_percent := COALESCE(NULLIF(v_item->>'discount_percent', '')::numeric, 0);
    v_item_tax_rate := COALESCE(NULLIF(v_item->>'tax_rate', '')::numeric, v_tax_rate);
    IF v_quantity <= 0 OR v_unit_price < 0 OR v_item_discount_percent < 0 OR v_item_discount_percent > 100 OR v_item_tax_rate < 0 THEN
      RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'كمية أو سعر أو خصم أو ضريبة أحد الأصناف غير صالح';
    END IF;
    v_item_subtotal := v_quantity * v_unit_price;
    v_item_discount := v_item_subtotal * (v_item_discount_percent / 100);
    v_item_tax := (v_item_subtotal - v_item_discount) * (v_item_tax_rate / 100);
    v_item_total := v_item_subtotal - v_item_discount + v_item_tax;
    v_subtotal := v_subtotal + v_item_subtotal;
  END LOOP;
  v_discount := v_subtotal * (v_discount_percent / 100);
  IF v_bonus > 0 THEN
    v_bonus_percent := CASE
      WHEN v_subtotal - v_discount > 0
        THEN (v_bonus / (v_subtotal - v_discount)) * 100
      ELSE 0
    END;
  ELSIF v_bonus_percent > 0 THEN
    v_bonus := (v_subtotal - v_discount) * (v_bonus_percent / 100);
  END IF;
  IF v_discount > v_subtotal OR v_bonus > v_subtotal - v_discount THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'الخصم أو البونص يتجاوز قيمة المشتريات';
  END IF;
  v_tax := (v_subtotal - v_discount - v_bonus) * (v_tax_rate / 100);
  v_total := v_subtotal - v_discount - v_bonus + v_tax;
  IF v_paid > v_total + 0.000001 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'الدفعة أكبر من إجمالي فاتورة الشراء';
  END IF;
  v_remaining := v_total - v_paid;
  v_base_total := round(v_total / v_rate, 2);
  v_base_subtotal := round(v_subtotal / v_rate, 2);
  v_base_discount := round(v_discount / v_rate, 2);
  v_base_bonus := round(v_bonus / v_rate, 2);
  v_base_tax := round(v_tax / v_rate, 2);
  v_base_paid := round(v_paid / v_rate, 2);

  INSERT INTO public.offline_operation_inbox (
    operation_id, company_id, operation_type, payload_hash, status, created_by
  ) VALUES (p_operation_id, v_company_id, 'purchase_invoice.create', v_payload_hash, 'processing', v_actor);

  INSERT INTO public.purchases (
    company_id, purchase_number, date, due_date, party_id, warehouse_id,
    subtotal, discount_amount, discount_percent, tax_amount, tax_rate, total_amount,
    paid_amount, remaining_amount, status, payment_status, payment_method, notes,
    created_by, created_at, updated_at, bonus_percent, bonus_amount, currency, exchange_rate,
    branch_id, period_id, original_subtotal, original_tax_amount, original_discount_amount,
    original_bonus_amount, original_total_amount, original_currency_code,
    base_currency_subtotal, base_currency_tax_amount, base_currency_discount_amount,
    base_currency_bonus_amount, base_currency_total_amount, base_currency_paid_amount,
    base_currency_remaining_amount, cash_box_id, cost_center_id, is_posted
  ) VALUES (
    v_company_id, NULL, v_date, v_due_date, v_party_id, v_warehouse_id,
    v_subtotal, v_discount, v_discount_percent, v_tax, v_tax_rate, v_total,
    v_paid, v_remaining, 'confirmed',
    CASE WHEN v_paid >= v_total - 0.01 THEN 'paid' WHEN v_paid > 0 THEN 'partial' ELSE 'unpaid' END,
    v_payment_method, NULLIF(p_payload->'header'->>'notes', ''),
    v_actor, now(), now(), v_bonus_percent, v_bonus, v_currency, v_rate,
    v_branch_id, v_period_id, v_subtotal, v_tax, v_discount, v_bonus, v_total, v_currency,
    v_base_subtotal, v_base_tax, v_base_discount, v_base_bonus, v_base_total,
    v_base_paid, round(v_remaining / v_rate, 2), v_cash_box_id, v_cost_center_id, false
  )
  RETURNING id, purchase_number INTO v_purchase_id, v_purchase_number;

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

    INSERT INTO public.purchase_items (
      purchase_id, product_id, product_name, quantity, unit_price,
      discount_percent, discount_amount, tax_rate, tax_amount, total,
      created_at, expiry_date
    ) VALUES (
      v_purchase_id, v_product_id, NULLIF(v_item->>'product_name', ''),
      v_quantity, v_unit_price, v_item_discount_percent, v_item_discount,
      v_item_tax_rate, v_item_tax, v_item_total, now(),
      NULLIF(v_item->>'expiry_date', '')::date
    ) RETURNING id INTO v_item_id;

    IF v_product_id IS NOT NULL THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.products p
        WHERE p.id = v_product_id AND p.company_id = v_company_id AND COALESCE(p.is_active, false) = true
      ) THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'أحد الأصناف لا يتبع الشركة أو غير نشط';
      END IF;
      -- Purchase item price is in transaction currency. Stock unit_cost is base currency.
      INSERT INTO public.stock_movements (
        company_id, product_id, warehouse_id, type, quantity, unit_cost,
        reference_type, reference_id, reference_line_id, notes,
        created_by, period_id, branch_id, created_at
      ) VALUES (
        v_company_id, v_product_id, v_warehouse_id, 'purchase_in', v_quantity,
        round(v_unit_price / v_rate, 6), 'purchase', v_purchase_id, v_item_id,
        'Purchase invoice ' || v_purchase_number, v_actor, v_period_id, v_branch_id, now()
      );
    END IF;
  END LOOP;

  SELECT id INTO v_inventory_account FROM public.chart_of_accounts
  WHERE company_id = v_company_id AND code = '1200' AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
  SELECT id INTO v_supplier_account FROM public.chart_of_accounts
  WHERE company_id = v_company_id AND code = '2100' AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
  IF v_inventory_account IS NULL OR v_supplier_account IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب المخزون 1200 أو الموردين 2100 غير مهيأ';
  END IF;
  IF v_tax > 0 THEN
    SELECT id INTO v_vat_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '2145' AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
    IF v_vat_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب ضريبة المدخلات 2145 غير مهيأ';
    END IF;
  END IF;
  IF v_bonus > 0 THEN
    SELECT id INTO v_bonus_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '5020' AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
    IF v_bonus_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب بونص المشتريات 5020 غير مهيأ';
    END IF;
  END IF;
  IF v_discount > 0 THEN
    SELECT id INTO v_discount_account FROM public.chart_of_accounts
    WHERE company_id = v_company_id AND code = '5010' AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
    IF v_discount_account IS NULL THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب خصومات المشتريات 5010 غير مهيأ';
    END IF;
  END IF;

  IF v_paid > 0 THEN
    IF v_payment_method = 'cash' THEN
      SELECT cb.account_id INTO v_cash_box_account FROM public.cash_boxes cb
      WHERE cb.id = v_cash_box_id AND cb.company_id = v_company_id;
      v_payment_account := v_cash_box_account;
      IF v_payment_account IS NULL THEN
        SELECT id INTO v_payment_account FROM public.chart_of_accounts
        WHERE company_id = v_company_id AND code = '1100'
          AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
      END IF;
    ELSIF v_payment_method = 'bank' THEN
      SELECT id INTO v_payment_account FROM public.chart_of_accounts
      WHERE company_id = v_company_id AND code = '1110'
        AND COALESCE(is_active, false) = true AND COALESCE(is_postable, false) = true LIMIT 1;
    END IF;
    IF v_payment_account IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.chart_of_accounts a
      WHERE a.id = v_payment_account AND a.company_id = v_company_id
        AND COALESCE(a.is_active, false) = true AND COALESCE(a.is_postable, false) = true
    ) THEN
      RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'حساب الصندوق أو البنك غير مهيأ';
    END IF;
  END IF;

  -- Journal details are already in base currency; the saved invoice rate is not re-applied.
  v_journal_result := public.post_journal_entry_v3(
    v_company_id, v_period_id, v_date,
    'ترحيل فاتورة شراء ' || v_purchase_number, v_purchase_number, v_actor, 'MANUAL',
    (
      SELECT jsonb_agg(detail) FROM (
        SELECT jsonb_build_object(
          'account_id', v_supplier_account, 'debit', 0, 'credit', v_base_total,
          'description', 'ذمم المورد - ' || v_purchase_number,
          'party_id', v_party_id, 'party_type', 'supplier',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) AS detail
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_inventory_account, 'debit', v_base_subtotal,
          'credit', 0, 'description', 'مشتريات ' || v_purchase_number,
          'currency_code', v_base_currency, 'exchange_rate', 1
        )
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_vat_account, 'debit', v_base_tax, 'credit', 0,
          'description', 'ضريبة مدخلات المشتريات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_tax > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_bonus_account, 'debit', 0, 'credit', v_base_bonus,
          'description', 'بونص المشتريات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_bonus > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_discount_account, 'debit', 0, 'credit', v_base_discount,
          'description', 'خصومات المشتريات',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_discount > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_supplier_account, 'debit', v_base_paid, 'credit', 0,
          'description', 'سداد فاتورة شراء ' || v_purchase_number,
          'party_id', v_party_id, 'party_type', 'supplier',
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_paid > 0
        UNION ALL
        SELECT jsonb_build_object(
          'account_id', v_payment_account, 'debit', 0, 'credit', v_base_paid,
          'description', 'صرف سداد فاتورة شراء ' || v_purchase_number,
          'cash_box_id', CASE WHEN v_payment_method = 'cash' THEN v_cash_box_id::text ELSE NULL END,
          'currency_code', v_base_currency, 'exchange_rate', 1
        ) WHERE v_paid > 0
      ) journal_lines
    ),
    v_base_currency, 1, v_cash_box_id, v_cost_center_id, v_branch_id, v_party_id,
    'purchase-invoice:' || p_operation_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean, false) = false THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'فشل إنشاء القيد المحاسبي لفاتورة الشراء';
  END IF;
  v_journal_id := (v_journal_result->>'entry_id')::uuid;
  v_journal_number := NULLIF(v_journal_result->>'entry_number', '')::integer;

  -- post_journal_entry_v3 creates the single cash-box movement from the
  -- cash_box_id journal detail and synchronizes the balance in the same transaction.

  IF v_remaining > 0 AND v_party_id IS NOT NULL THEN
    INSERT INTO public.party_transactions (
      party_id, reference_id, reference_type, reference_number, amount,
      type, transaction_date, description, is_posted, posted_at, posted_by,
      company_id, created_at, updated_at
    ) VALUES (
      v_party_id, v_purchase_id, 'purchase_invoice', v_purchase_number, round(v_remaining / v_rate, 2),
      'credit', v_date, 'فاتورة شراء رقم ' || v_purchase_number,
      true, now(), v_actor, v_company_id, now(), now()
    );
  END IF;

  UPDATE public.purchases
  SET is_posted = true, journal_entry_id = v_journal_id, posted_at = now(), updated_at = now()
  WHERE id = v_purchase_id AND company_id = v_company_id;

  v_result := jsonb_build_object(
    'success', true, 'document_id', v_purchase_id,
    'document_number', v_purchase_number,
    'purchase_id', v_purchase_id, 'purchase_number', v_purchase_number,
    'journal_entry_id', v_journal_id, 'journal_entry_number', v_journal_number,
    'duplicate', false
  );
  UPDATE public.offline_operation_inbox
  SET status = 'completed', result = v_result, completed_at = now()
  WHERE operation_id = p_operation_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_purchase_invoice_create_v1(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_purchase_invoice_create_v1(uuid, jsonb) TO authenticated;
