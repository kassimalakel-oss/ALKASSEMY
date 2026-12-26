-- Atomic server-side acceptance for offline sales invoices.
-- The inbox row, invoice, invoice lines, stock movements and journal are one transaction.
-- Existing RLS policies are not modified. The new inbox is private to this SECURITY DEFINER RPC.

CREATE TABLE IF NOT EXISTS public.offline_operation_inbox (
  operation_id uuid PRIMARY KEY,
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  operation_type text NOT NULL,
  payload_hash text NOT NULL,
  status text NOT NULL DEFAULT 'processing'
    CHECK (status IN ('processing', 'completed')),
  result jsonb,
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz
);

ALTER TABLE public.offline_operation_inbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.offline_operation_inbox FROM PUBLIC, anon, authenticated;

-- Enforce stock availability under a row lock for every stock-out movement.
-- This also protects sales created by other clients while the atomic RPC is rolled out.
CREATE OR REPLACE FUNCTION public.trg_stock_movement_apply()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_dir text;
  v_delta numeric;
  v_new_bal numeric;
  v_branch uuid;
  v_current_balance numeric;
BEGIN
  SELECT direction INTO v_dir
  FROM public.movement_type_direction
  WHERE type = NEW.type;

  IF v_dir IS NULL THEN
    RAISE EXCEPTION 'نوع حركة غير معروف: % — أضفه إلى movement_type_direction', NEW.type;
  END IF;

  IF NEW.quantity IS NULL OR NEW.quantity <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '22023',
      MESSAGE = 'يجب أن تكون كمية حركة المخزون أكبر من صفر';
  END IF;

  IF NEW.branch_id IS NULL THEN
    SELECT branch_id INTO v_branch
    FROM public.warehouses
    WHERE id = NEW.warehouse_id;
    NEW.branch_id := v_branch;
  END IF;

  v_delta := CASE WHEN v_dir = 'in' THEN NEW.quantity ELSE -NEW.quantity END;
  PERFORM set_config('app.stock_engine', 'engine', true);

  -- Create a zero row if this product has never moved in this warehouse.
  INSERT INTO public.product_stock
    (company_id, product_id, warehouse_id, quantity, updated_at)
  VALUES
    (NEW.company_id, NEW.product_id, NEW.warehouse_id, 0, now())
  ON CONFLICT (company_id, product_id, warehouse_id) DO NOTHING;

  -- The row lock serializes concurrent sales of the same product/warehouse.
  SELECT COALESCE(quantity, 0) INTO v_current_balance
  FROM public.product_stock
  WHERE company_id = NEW.company_id
    AND product_id = NEW.product_id
    AND warehouse_id = NEW.warehouse_id
  FOR UPDATE;

  IF v_dir = 'out' AND v_current_balance < NEW.quantity THEN
    RAISE EXCEPTION USING ERRCODE = 'P0001',
      MESSAGE = format(
        'INSUFFICIENT_STOCK: المنتج %s في المستودع %s، المتاح %s والمطلوب %s',
        NEW.product_id, NEW.warehouse_id, v_current_balance, NEW.quantity
      );
  END IF;

  UPDATE public.product_stock
  SET quantity = v_current_balance + v_delta,
      updated_at = now()
  WHERE company_id = NEW.company_id
    AND product_id = NEW.product_id
    AND warehouse_id = NEW.warehouse_id;

  INSERT INTO public.item_warehouse_stock
    (product_id, warehouse_id, quantity, updated_at)
  VALUES
    (NEW.product_id, NEW.warehouse_id, v_delta, now())
  ON CONFLICT (product_id, warehouse_id)
  DO UPDATE SET quantity = item_warehouse_stock.quantity + v_delta,
                updated_at = now()
  RETURNING quantity INTO v_new_bal;

  NEW.before_quantity := v_new_bal - v_delta;
  NEW.after_quantity := v_new_bal;

  UPDATE public.products
  SET quantity = COALESCE(quantity, 0) + v_delta
  WHERE id = NEW.product_id
    AND company_id = NEW.company_id;

  IF NEW.branch_id IS NOT NULL THEN
    INSERT INTO public.branch_inventory
      (branch_id, product_id, warehouse_id, quantity, last_updated)
    VALUES
      (NEW.branch_id, NEW.product_id, NEW.warehouse_id, v_delta, now())
    ON CONFLICT (branch_id, product_id)
    DO UPDATE SET quantity = branch_inventory.quantity + v_delta,
                  last_updated = now();
  END IF;

  RETURN NEW;
END;
$function$;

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
      created_at, expiry_date, cost_per_unit_base, cost_currency_code
    ) VALUES (
      v_invoice_id, v_product_id, NULLIF(v_item->>'product_name', ''),
      v_quantity, v_unit_price, v_item_discount_percent, v_item_discount,
      v_item_tax_rate, v_item_tax, v_item_total,
      now(), NULLIF(v_item->>'expiry_date', '')::date,
      v_cost, v_cost_currency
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

REVOKE ALL ON FUNCTION public.sync_sales_invoice_create_v1(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_sales_invoice_create_v1(uuid, jsonb) TO authenticated;
