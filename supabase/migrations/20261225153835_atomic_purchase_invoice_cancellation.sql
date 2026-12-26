-- Atomic, idempotent cancellation for posted purchase invoices.
-- This is a compensating operation: original journal and stock rows remain immutable.
-- No RLS policies or table grants are changed by this migration.
BEGIN;

ALTER TABLE public.purchases
  ADD COLUMN IF NOT EXISTS cancellation_journal_entry_id uuid
    REFERENCES public.journal_entries(id),
  ADD COLUMN IF NOT EXISTS cancellation_operation_id uuid,
  ADD COLUMN IF NOT EXISTS cancelled_at timestamptz,
  ADD COLUMN IF NOT EXISTS cancelled_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS cancellation_reason text;

ALTER TABLE public.party_transactions
  ADD COLUMN IF NOT EXISTS reverses_transaction_id uuid;

CREATE UNIQUE INDEX IF NOT EXISTS purchases_one_cancellation_operation_uidx
  ON public.purchases(cancellation_operation_id)
  WHERE cancellation_operation_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS party_transactions_one_reversal_per_transaction_uidx
  ON public.party_transactions(reverses_transaction_id)
  WHERE reverses_transaction_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.cancel_purchase_invoice_v1(
  p_purchase_id uuid,
  p_reason text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_purchase public.purchases%ROWTYPE;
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
  v_movement record;
  v_party_tx_count integer;
  v_party_tx_amount numeric;
  v_party_tx_type text;
  v_party_tx_id uuid;
  v_party_expected numeric;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='يجب تسجيل الدخول لإلغاء فاتورة الشراء';
  END IF;
  IF p_purchase_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',
      MESSAGE='معرّف فاتورة الشراء مطلوب';
  END IF;

  SELECT * INTO v_purchase
    FROM public.purchases
   WHERE id=p_purchase_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',
      MESSAGE='فاتورة الشراء غير موجودة';
  END IF;

  v_reason := COALESCE(
    NULLIF(left(btrim(COALESCE(p_reason,'')),500),''),
    'إلغاء فاتورة شراء '||COALESCE(v_purchase.purchase_number,p_purchase_id::text)
  );
  v_operation_hash := md5('purchase-invoice-cancel:'||p_purchase_id::text);
  v_operation_id := (
    substr(v_operation_hash,1,8)||'-'||substr(v_operation_hash,9,4)||'-'||
    substr(v_operation_hash,13,4)||'-'||substr(v_operation_hash,17,4)||'-'||
    substr(v_operation_hash,21,12)
  )::uuid;
  v_payload_hash := md5(jsonb_build_object(
    'purchase_id',p_purchase_id,'reason',v_reason
  )::text);

  PERFORM pg_advisory_xact_lock(
    hashtextextended('purchase-invoice-cancel:'||p_purchase_id::text,0)
  );
  PERFORM set_config('app.operation_id',v_operation_id::text,true);

  SELECT * INTO v_existing
    FROM public.offline_operation_inbox
   WHERE operation_id=v_operation_id
   FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_purchase.company_id
       OR v_existing.operation_type<>'purchase_invoice.cancel'
       OR v_existing.payload_hash IS DISTINCT FROM v_payload_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: معرّف إلغاء فاتورة الشراء مرتبط ببيانات أو مستخدم مختلف';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='عملية إلغاء فاتورة الشراء قيد المعالجة؛ أعد المحاولة لاحقاً';
  END IF;

  IF lower(COALESCE(v_purchase.status,'')) IN ('cancelled','canceled')
     OR v_purchase.cancelled_at IS NOT NULL
     OR v_purchase.cancellation_operation_id IS NOT NULL
     OR v_purchase.cancellation_journal_entry_id IS NOT NULL THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='CONFLICT: فاتورة الشراء ملغاة مسبقاً دون سجل عملية مطابق';
  END IF;
  IF COALESCE(v_purchase.is_posted,false)=false
     OR v_purchase.journal_entry_id IS NULL
     OR lower(COALESCE(v_purchase.status,'')) NOT IN ('confirmed','posted','completed') THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء فاتورة شراء غير مرحلة بهذا المسار';
  END IF;

  SELECT up.company_id,up.role,up.user_type,up.is_active
    INTO v_profile
    FROM public.user_profiles up
   WHERE up.id=v_actor;
  IF NOT FOUND OR COALESCE(v_profile.is_active,false)=false
     OR v_profile.company_id IS DISTINCT FROM v_purchase.company_id THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='المستخدم غير مخول لإلغاء فاتورة شراء هذه الشركة';
  END IF;
  IF v_purchase.branch_id IS NOT NULL
     AND lower(COALESCE(v_profile.role,'')) NOT IN ('admin','owner')
     AND lower(COALESCE(v_profile.user_type,'')) NOT IN ('admin','owner')
     AND NOT EXISTS (
       SELECT 1 FROM public.user_branches ub
        WHERE ub.user_id=v_actor
          AND ub.company_id=v_purchase.company_id
          AND ub.branch_id=v_purchase.branch_id
          AND lower(COALESCE(ub.access_level,'')) IN ('write','admin')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='ليس للمستخدم صلاحية إلغاء فواتير الشراء في هذا الفرع';
  END IF;

  -- Lock source lines before checking returns. The purchase-return item
  -- trigger takes the same locks, so cancellation and return creation serialize.
  PERFORM pi.id
    FROM public.purchase_items pi
   WHERE pi.purchase_id=p_purchase_id
   ORDER BY pi.id
   FOR UPDATE;

  -- Refuse to cancel if the current purchase lines and their active stock
  -- receipts have drifted apart. This prevents a partial stock reversal when
  -- historical movements or source lines were modified outside the RPC.
  IF EXISTS (
    WITH expected AS (
      SELECT p.company_id,pi.product_id,p.warehouse_id,sum(pi.quantity) AS quantity
        FROM public.purchase_items pi
        JOIN public.purchases p ON p.id=pi.purchase_id
       WHERE pi.purchase_id=p_purchase_id
         AND pi.product_id IS NOT NULL
       GROUP BY p.company_id,pi.product_id,p.warehouse_id
    ), actual AS (
      SELECT sm.company_id,sm.product_id,sm.warehouse_id,sum(sm.quantity) AS quantity
        FROM public.stock_movements sm
       WHERE sm.reference_id=p_purchase_id
         AND sm.reference_type='purchase'
         AND sm.type='purchase_in'
         AND NOT EXISTS (
           SELECT 1 FROM public.stock_movements reversed
            WHERE reversed.reverses_movement_id=sm.id
         )
       GROUP BY sm.company_id,sm.product_id,sm.warehouse_id
    )
    SELECT 1
      FROM expected e
      FULL JOIN actual a USING(company_id,product_id,warehouse_id)
     WHERE abs(COALESCE(e.quantity,0)-COALESCE(a.quantity,0))>0.000001
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='تفاصيل فاتورة الشراء لا تطابق حركات الاستلام المخزنية الفعّالة؛ تعذر الإلغاء بأمان';
  END IF;

  -- External allocations must be reversed first. This keeps installment
  -- vouchers, their cash-box journals and supplier allocations consistent.
  IF EXISTS (
       SELECT 1 FROM public.payments p WHERE p.purchase_id=p_purchase_id
     )
     OR EXISTS (
       SELECT 1 FROM public.payment_vouchers pv
        WHERE pv.source_document_type='purchase_invoice'
          AND pv.source_document_id=p_purchase_id
          AND lower(COALESCE(pv.status,'')) NOT IN ('cancelled','canceled')
     )
     OR EXISTS (
       SELECT 1 FROM public.purchase_returns pr
        WHERE pr.purchase_id=p_purchase_id
          AND lower(COALESCE(pr.status,'')) NOT IN ('cancelled','canceled')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء فاتورة الشراء قبل إلغاء سندات الدفعات والمرتجعات المرتبطة بها';
  END IF;

  SELECT je.id,je.company_id,je.branch_id,je.period_id,je.cost_center_id,
         je.party_id,je.date,je.currency_code,je.exchange_rate,je.cash_box_id,
         je.is_posted,je.is_deleted
    INTO v_original
    FROM public.journal_entries je
   WHERE je.id=v_purchase.journal_entry_id
   FOR UPDATE;
  IF NOT FOUND OR v_original.company_id IS DISTINCT FROM v_purchase.company_id
     OR COALESCE(v_original.is_posted,false)=false
     OR COALESCE(v_original.is_deleted,false)=true THEN
    RAISE EXCEPTION USING ERRCODE='23503',
      MESSAGE='القيد الأصلي لفاتورة الشراء غير موجود أو غير صالح للإلغاء';
  END IF;

  SELECT COALESCE(NULLIF(cs.base_currency_code,''),cur.code,'YER')
    INTO v_base_currency
    FROM public.company_settings cs
    LEFT JOIN public.currencies cur ON cur.id=cs.base_currency_id
   WHERE cs.company_id=v_purchase.company_id
   LIMIT 1;
  v_base_currency := COALESCE(v_base_currency,'YER');

  -- Post the reversal in today's active open period, not in a closed source period.
  SELECT fp.id INTO v_period_id
    FROM public.fiscal_periods fp
   WHERE fp.company_id=v_purchase.company_id
     AND COALESCE(fp.is_active,false)=true
     AND COALESCE(fp.is_closed,false)=false
     AND current_date BETWEEN fp.start_date AND fp.end_date
   ORDER BY fp.start_date DESC,fp.period_number DESC
   LIMIT 1
   FOR UPDATE;
  IF v_period_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='لا توجد فترة مالية نشطة ومفتوحة تشمل تاريخ الإلغاء الحالي';
  END IF;

  SELECT count(*),
         COALESCE(sum(COALESCE(jd.base_currency_debit,
                               jd.debit*COALESCE(jd.exchange_rate,1))),0),
         COALESCE(sum(COALESCE(jd.base_currency_credit,
                               jd.credit*COALESCE(jd.exchange_rate,1))),0)
    INTO v_detail_count,v_base_debit,v_base_credit
    FROM public.journal_details jd
   WHERE jd.entry_id=v_original.id;
  IF v_detail_count=0 OR abs(v_base_debit-v_base_credit)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='القيد الأصلي لفاتورة الشراء فارغ أو غير متوازن؛ أُلغي الإجراء دون تغيير';
  END IF;

  SELECT jsonb_agg(jsonb_build_object(
    'account_id',jd.account_id,
    'debit',COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1)),
    'credit',COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1)),
    'description','عكس: '||COALESCE(jd.description,'سطر قيد فاتورة الشراء'),
    'party_id',jd.party_id,
    'party_type',jd.party_type,
    'cash_box_id',jd.cash_box_id,
    'currency_code',v_base_currency,
    'exchange_rate',1
  ) ORDER BY jd.id)
    INTO v_details
    FROM public.journal_details jd
   WHERE jd.entry_id=v_original.id;
  IF v_details IS NULL OR jsonb_array_length(v_details)=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا توجد تفاصيل قابلة للعكس في القيد الأصلي';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES (
    v_operation_id,v_purchase.company_id,'purchase_invoice.cancel',
    v_payload_hash,'processing',v_actor
  );

  -- Serialize against all stock writers touching the invoice's active product/warehouse pairs.
  PERFORM ps.company_id
    FROM public.product_stock ps
   WHERE EXISTS (
     SELECT 1 FROM public.stock_movements original
      WHERE original.reference_id=p_purchase_id
        AND original.reference_type='purchase'
        AND original.type='purchase_in'
        AND NOT EXISTS (
          SELECT 1 FROM public.stock_movements reversed
           WHERE reversed.reverses_movement_id=original.id
        )
        AND original.company_id=ps.company_id
        AND original.product_id=ps.product_id
        AND original.warehouse_id=ps.warehouse_id
   )
   ORDER BY ps.company_id,ps.product_id,ps.warehouse_id
   FOR UPDATE OF ps;

  -- Do not remove a receipt after any later net outbound movement: COGS and
  -- historical stock valuation are not re-costed by this ERP yet.
  IF EXISTS (
    SELECT 1
      FROM public.stock_movements original
      JOIN public.stock_movements later
        ON later.company_id=original.company_id
       AND later.product_id=original.product_id
       AND later.warehouse_id=original.warehouse_id
       AND (later.created_at,later.id)>(original.created_at,original.id)
      JOIN public.movement_type_direction direction
        ON direction.type=later.type AND direction.direction='out'
     WHERE original.reference_id=p_purchase_id
       AND original.reference_type='purchase'
       AND original.type='purchase_in'
       AND NOT EXISTS (
         SELECT 1 FROM public.stock_movements reversed_original
          WHERE reversed_original.reverses_movement_id=original.id
       )
       -- Ignore both sides of an already reversed movement pair. A
       -- reversal_out of a cancelled return is not stock consumed by sales.
       AND later.reverses_movement_id IS NULL
       AND NOT EXISTS (
         SELECT 1 FROM public.stock_movements reversed_later
          WHERE reversed_later.reverses_movement_id=later.id
       )
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء الفاتورة بعد استهلاك أصنافها في حركات صرف لاحقة؛ عالج الحركات وتكلفة المخزون أولاً';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.stock_movements original
      LEFT JOIN public.product_stock ps
        ON ps.company_id=original.company_id
       AND ps.product_id=original.product_id
       AND ps.warehouse_id=original.warehouse_id
     WHERE original.reference_id=p_purchase_id
       AND original.reference_type='purchase'
       AND original.type='purchase_in'
       AND NOT EXISTS (
         SELECT 1 FROM public.stock_movements reversed
          WHERE reversed.reverses_movement_id=original.id
       )
     GROUP BY original.company_id,original.product_id,original.warehouse_id,ps.quantity
    HAVING COALESCE(ps.quantity,0)+0.000001 < sum(original.quantity)
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='الرصيد المخزني الحالي لا يكفي لعكس كمية فاتورة الشراء؛ لم يتم إجراء أي تغيير';
  END IF;

  FOR v_movement IN
    SELECT sm.*
      FROM public.stock_movements sm
     WHERE sm.reference_id=p_purchase_id
       AND sm.reference_type='purchase'
       AND sm.type='purchase_in'
       AND NOT EXISTS (
         SELECT 1 FROM public.stock_movements reversed
          WHERE reversed.reverses_movement_id=sm.id
       )
     ORDER BY sm.company_id,sm.product_id,sm.warehouse_id,sm.id
     FOR UPDATE
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM public.movement_type_direction mtd
       WHERE mtd.type='reversal_out' AND mtd.direction='out'
    ) THEN
      RAISE EXCEPTION USING ERRCODE='P0001',
        MESSAGE='نوع حركة عكس مخزون الشراء reversal_out غير مهيأ';
    END IF;
    INSERT INTO public.stock_movements(
      company_id,product_id,warehouse_id,type,quantity,unit_cost,
      reference_type,reference_id,reference_line_id,batch_id,
      reverses_movement_id,notes,created_by,period_id,branch_id,created_at
    ) VALUES (
      v_movement.company_id,v_movement.product_id,v_movement.warehouse_id,
      'reversal_out',v_movement.quantity,COALESCE(v_movement.unit_cost,0),
      'purchase_cancellation',p_purchase_id,v_movement.reference_line_id,
      v_movement.batch_id,v_movement.id,
      'إلغاء فاتورة شراء '||COALESCE(v_purchase.purchase_number,''),
      v_actor,v_period_id,v_movement.branch_id,now()
    );
  END LOOP;

  -- Reverse every journal detail in base currency. The posting routine owns
  -- cash-box movement/balance synchronization and all journal-side triggers.
  v_journal_result := public.post_journal_entry_v3(
    v_purchase.company_id,v_period_id,current_date,
    'إلغاء فاتورة شراء '||COALESCE(v_purchase.purchase_number,''),
    'CANCEL-'||COALESCE(v_purchase.purchase_number,p_purchase_id::text),
    v_actor,'REVERSAL',v_details,v_base_currency,1,
    v_original.cash_box_id,v_original.cost_center_id,v_original.branch_id,
    v_original.party_id,'purchase-invoice-cancel:'||p_purchase_id::text
  );
  IF COALESCE((v_journal_result->>'success')::boolean,false)=false
     OR NULLIF(v_journal_result->>'entry_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001',
      MESSAGE='فشل إنشاء القيد العكسي لفاتورة الشراء';
  END IF;
  v_reversal_journal_id := (v_journal_result->>'entry_id')::uuid;

  -- Reverse only the supplier-ledger row that is still active after any
  -- previous revisions. Every reversal points to its exact source transaction.
  SELECT count(*),min(pt.amount),max(pt.type::text),
         (array_agg(pt.id ORDER BY pt.id))[1]
    INTO v_party_tx_count,v_party_tx_amount,v_party_tx_type,v_party_tx_id
    FROM public.party_transactions pt
   WHERE pt.party_id=v_purchase.party_id
     AND pt.company_id=v_purchase.company_id
     AND pt.reference_id=p_purchase_id
     AND pt.reference_type='purchase_invoice'
     AND pt.reference_number=v_purchase.purchase_number
     AND COALESCE(pt.is_posted,false)=true
     AND NOT EXISTS (
       SELECT 1 FROM public.party_transactions reversed
        WHERE reversed.reverses_transaction_id=pt.id
     );
  SELECT COALESCE(sum(
    COALESCE(jd.base_currency_credit,jd.credit*COALESCE(jd.exchange_rate,1))-
    COALESCE(jd.base_currency_debit,jd.debit*COALESCE(jd.exchange_rate,1))
  ),0)
    INTO v_party_expected
    FROM public.journal_details jd
   WHERE jd.entry_id=v_original.id
     AND jd.party_id=v_purchase.party_id;

  IF v_party_tx_count>1 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='توجد حركات مورد فعّالة مكررة لهذه الفاتورة؛ تعذر عكس كشف المورد بأمان';
  ELSIF v_party_tx_count=1 THEN
    IF lower(COALESCE(v_party_tx_type,''))<>'credit' THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='اتجاه حركة المورد الأصلية غير متوقع؛ تعذر إلغاء الفاتورة بأمان';
    END IF;
    IF abs(v_party_tx_amount-v_party_expected)>0.01 THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='حركة المورد لا تطابق صافي رصيد المورد في القيد الأصلي؛ تعذر الإلغاء بأمان';
    END IF;
    INSERT INTO public.party_transactions(
      party_id,reference_id,reference_type,reference_number,amount,type,
      transaction_date,description,is_posted,posted_at,posted_by,
      company_id,created_at,updated_at,reverses_transaction_id
    ) VALUES (
      v_purchase.party_id,p_purchase_id,'purchase_invoice',
      'CANCEL-'||v_purchase.purchase_number,v_party_tx_amount,'debit',
      current_date,'عكس فاتورة شراء '||v_purchase.purchase_number,
      true,now(),v_actor,v_purchase.company_id,now(),now(),v_party_tx_id
    );
  ELSIF abs(v_party_expected)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='يوجد رصيد مورد في القيد الأصلي دون حركة مقابلة في كشف المورد؛ تعذر الإلغاء بأمان';
  END IF;

  UPDATE public.purchases
     SET status='cancelled',
         payment_status='cancelled',
         cancellation_journal_entry_id=v_reversal_journal_id,
         cancellation_operation_id=v_operation_id,
         cancelled_at=now(),
         cancelled_by=v_actor,
         cancellation_reason=v_reason,
         updated_at=now()
   WHERE id=p_purchase_id
     AND company_id=v_purchase.company_id
     AND cancellation_operation_id IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE='تغيرت حالة فاتورة الشراء أثناء الإلغاء؛ أعد المحاولة';
  END IF;

  v_result := jsonb_build_object(
    'success',true,
    'purchase_id',p_purchase_id,
    'purchase_number',v_purchase.purchase_number,
    'original_journal_entry_id',v_original.id,
    'cancellation_journal_entry_id',v_reversal_journal_id,
    'cancellation_operation_id',v_operation_id,
    'cancelled_at',now(),
    'duplicate',false
  );
  UPDATE public.offline_operation_inbox
     SET status='completed',result=v_result,completed_at=now()
   WHERE operation_id=v_operation_id;
  RETURN v_result;
END;
$function$;

-- A status-only UPDATE must never bypass the compensating transaction.
-- The trigger verifies that the RPC has already produced the journal, stock
-- and supplier-ledger reversals in this same transaction.
CREATE OR REPLACE FUNCTION public.guard_purchase_invoice_atomic_cancellation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $guard$
DECLARE
  v_operation_valid boolean := false;
  v_journal_valid boolean := false;
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status
     AND lower(COALESCE(NEW.status::text,'')) IN ('cancelled','canceled') THEN
    IF NEW.cancellation_operation_id IS NULL
       OR NEW.cancellation_journal_entry_id IS NULL
       OR NEW.cancelled_at IS NULL
       OR NEW.cancelled_by IS DISTINCT FROM auth.uid()
       OR current_setting('app.operation_id',true)
            IS DISTINCT FROM NEW.cancellation_operation_id::text THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='لا يمكن تغيير حالة فاتورة الشراء إلى ملغاة خارج مسار الإلغاء الذري';
    END IF;

    SELECT EXISTS (
      SELECT 1 FROM public.offline_operation_inbox inbox
       WHERE inbox.operation_id=NEW.cancellation_operation_id
         AND inbox.company_id=NEW.company_id
         AND inbox.operation_type='purchase_invoice.cancel'
         AND inbox.status='processing'
         AND inbox.created_by=auth.uid()
    ) INTO v_operation_valid;
    IF NOT v_operation_valid THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='سجل عملية الإلغاء الذرية غير موجود أو غير مطابق';
    END IF;

    SELECT EXISTS (
      SELECT 1 FROM public.journal_entries je
       WHERE je.id=NEW.cancellation_journal_entry_id
         AND je.company_id=NEW.company_id
         AND COALESCE(je.is_posted,false)=true
         AND COALESCE(je.is_deleted,false)=false
    ) INTO v_journal_valid;
    IF NOT v_journal_valid THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='القيد العكسي غير مرحل؛ لا يمكن اعتماد إلغاء فاتورة الشراء';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.stock_movements original
       WHERE original.reference_id=OLD.id
         AND original.reference_type='purchase'
         AND original.type='purchase_in'
         AND NOT EXISTS (
           SELECT 1 FROM public.stock_movements reversed
            WHERE reversed.reverses_movement_id=original.id
         )
    ) OR EXISTS (
      SELECT 1 FROM public.party_transactions original
       WHERE original.reference_id=OLD.id
         AND original.reference_type='purchase_invoice'
         AND original.reference_number=OLD.purchase_number
         AND COALESCE(original.is_posted,false)=true
         AND NOT EXISTS (
           SELECT 1 FROM public.party_transactions reversed
            WHERE reversed.reverses_transaction_id=original.id
         )
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='لم تكتمل عكوسات المخزون أو كشف المورد؛ رُفض تغيير حالة الفاتورة';
    END IF;

    IF EXISTS (SELECT 1 FROM public.payments p WHERE p.purchase_id=OLD.id)
       OR EXISTS (
         SELECT 1 FROM public.payment_vouchers pv
          WHERE pv.source_document_type='purchase_invoice'
            AND pv.source_document_id=OLD.id
            AND lower(COALESCE(pv.status::text,'')) NOT IN ('cancelled','canceled')
       )
       OR EXISTS (
         SELECT 1 FROM public.purchase_returns pr
          WHERE pr.purchase_id=OLD.id
            AND lower(COALESCE(pr.status::text,'')) NOT IN ('cancelled','canceled')
       ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='توجد دفعات أو مرتجعات فعّالة مرتبطة بفاتورة الشراء';
    END IF;
  END IF;
  RETURN NEW;
END;
$guard$;

DROP TRIGGER IF EXISTS trg_guard_purchase_invoice_atomic_cancellation
  ON public.purchases;
CREATE TRIGGER trg_guard_purchase_invoice_atomic_cancellation
BEFORE UPDATE OF status ON public.purchases
FOR EACH ROW
EXECUTE FUNCTION public.guard_purchase_invoice_atomic_cancellation();

-- Prevent a return item that waited on the source-line lock from being
-- attached after the purchase invoice has been cancelled.
CREATE OR REPLACE FUNCTION public.guard_purchase_return_source_line()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $return_guard$
DECLARE
  v_purchase_id uuid;
  v_company_id uuid;
  v_source_purchase_id uuid;
  v_source_product_id uuid;
  v_source_quantity numeric;
  v_source_unit_price numeric;
  v_exchange_rate numeric;
  v_purchase_status text;
  v_purchase_posted boolean;
  v_cost numeric;
  v_already_returned numeric;
BEGIN
  SELECT pr.purchase_id, pr.company_id, p.status, p.is_posted
    INTO v_purchase_id, v_company_id, v_purchase_status, v_purchase_posted
  FROM public.purchase_returns pr
  JOIN public.purchases p ON p.id=pr.purchase_id
  WHERE pr.id = NEW.return_id
  FOR UPDATE OF pr,p;

  IF v_purchase_id IS NULL OR v_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23503',
      MESSAGE = 'مستند الشراء الأصلي أو الشركة المرتبطة بمرتجع المشتريات غير موجودة';
  END IF;
  IF COALESCE(v_purchase_posted,false)=false
     OR lower(COALESCE(v_purchase_status,'')) IN ('cancelled','canceled') THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا يمكن إنشاء مرتجع من فاتورة شراء غير مرحلة أو ملغاة';
  END IF;

  IF NEW.product_id IS NULL THEN
    NEW.cost_per_unit_base := NULL;
    RETURN NEW;
  END IF;

  IF NEW.source_item_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'يجب ربط سطر مرتجع المشتريات بسطر الشراء الأصلي لحماية الكمية والتكلفة';
  END IF;

  SELECT pi.purchase_id, pi.product_id, COALESCE(pi.quantity, 0),
         pi.unit_price, p.exchange_rate
    INTO v_source_purchase_id, v_source_product_id, v_source_quantity,
         v_source_unit_price, v_exchange_rate
  FROM public.purchase_items pi
  JOIN public.purchases p ON p.id = pi.purchase_id
  WHERE pi.id = NEW.source_item_id
    AND p.company_id = v_company_id
  FOR UPDATE OF pi;

  IF NOT FOUND OR v_source_purchase_id IS DISTINCT FROM v_purchase_id
     OR v_source_product_id IS DISTINCT FROM NEW.product_id THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'سطر المصدر لا ينتمي إلى مستند الشراء أو الصنف المحدد';
  END IF;

  IF v_source_unit_price IS NULL OR v_source_unit_price < 0
     OR v_exchange_rate IS NULL OR v_exchange_rate <= 0 THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = 'لا يمكن اشتقاق تكلفة شراء تاريخية صحيحة بالعملة الأساسية';
  END IF;

  v_cost := v_source_unit_price / v_exchange_rate;

  SELECT COALESCE(SUM(ri.quantity), 0)
    INTO v_already_returned
  FROM public.purchase_return_items ri
  JOIN public.purchase_returns rh ON rh.id = ri.return_id
  WHERE ri.source_item_id = NEW.source_item_id
    AND ri.id IS DISTINCT FROM NEW.id
    AND rh.company_id = v_company_id
    AND COALESCE(rh.status, '') <> 'cancelled';

  IF NEW.quantity IS NULL OR NEW.quantity <= 0
     OR v_already_returned + NEW.quantity > v_source_quantity THEN
    RAISE EXCEPTION USING ERRCODE = '23514',
      MESSAGE = format(
        'كمية المرتجع تتجاوز الكمية المتبقية في سطر الشراء. الأصل=%s، المرتجع السابق=%s، المطلوب=%s',
        v_source_quantity, v_already_returned, NEW.quantity
      );
  END IF;

  NEW.cost_per_unit_base := v_cost;
  RETURN NEW;
END;
$return_guard$;

COMMIT;
