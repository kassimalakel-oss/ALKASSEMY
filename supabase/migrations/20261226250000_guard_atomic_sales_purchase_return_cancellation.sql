BEGIN;

CREATE OR REPLACE FUNCTION public.guard_pos_transaction_posting_completion_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
BEGIN
  IF OLD.is_posted=true AND (
       NEW.is_posted IS DISTINCT FROM true
       OR NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء ترحيل بيع POS؛ استخدم مستنداً عكسياً';
  END IF;
  IF NEW.is_posted IS DISTINCT FROM true OR OLD.is_posted=true THEN
    RETURN NEW;
  END IF;
  IF NEW.journal_entry_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.journal_entries je
    WHERE je.id=NEW.journal_entry_id AND je.company_id=NEW.company_id
      AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
      AND je.idempotency_key='pos:'||NEW.id::text
  ) OR EXISTS (
    SELECT 1 FROM public.pos_transaction_items i
    WHERE i.transaction_id=NEW.id
      AND NOT EXISTS (
        SELECT 1 FROM public.stock_movements sm
        WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_transaction'
          AND sm.reference_id=NEW.id AND sm.reference_line_id=i.id
          AND sm.product_id=i.product_id AND sm.type='sale_out'
          AND abs(sm.quantity-i.quantity)<=0.000001
          AND abs(COALESCE((SELECT sum(a.quantity)
            FROM public.stock_movement_batch_allocations a
            WHERE a.stock_movement_id=sm.id AND a.direction='out'),0)-sm.quantity)<=0.000001
      )
  ) OR (
    SELECT count(*) FROM public.stock_movements sm
    WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_transaction'
      AND sm.reference_id=NEW.id AND sm.type='sale_out'
  ) <> (
    SELECT count(*) FROM public.pos_transaction_items i WHERE i.transaction_id=NEW.id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد ترحيل POS دون قيد صحيح وحركة مخزون وتخصيص دفعات لكل سطر';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_pos_transaction_posting_completion ON public.pos_transactions;
CREATE TRIGGER trg_guard_pos_transaction_posting_completion
AFTER UPDATE OF is_posted,journal_entry_id ON public.pos_transactions
FOR EACH ROW EXECUTE FUNCTION public.guard_pos_transaction_posting_completion_v1();

CREATE OR REPLACE FUNCTION public.guard_pos_return_posting_completion_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
BEGIN
  IF OLD.is_posted=true AND (
       NEW.is_posted IS DISTINCT FROM true
       OR NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء ترحيل مرتجع POS؛ استخدم عملية إلغاء عكسية';
  END IF;
  IF NEW.is_posted IS DISTINCT FROM true OR OLD.is_posted=true THEN
    RETURN NEW;
  END IF;
  IF COALESCE(NEW.status,'completed') IN ('cancelled','canceled','voided')
     OR NEW.journal_entry_id IS NULL OR NOT EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=NEW.journal_entry_id AND je.company_id=NEW.company_id
         AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
         AND je.idempotency_key='sales-return:'||NEW.id::text
     ) OR NOT EXISTS (
       SELECT 1 FROM public.pos_transactions t
       WHERE t.id=NEW.original_transaction_id AND t.company_id=NEW.company_id
         AND COALESCE(t.is_posted,false) AND NOT COALESCE(t.is_voided,false)
         AND t.journal_entry_id IS NOT NULL
     ) OR EXISTS (
       SELECT 1 FROM public.pos_return_items ri
       WHERE ri.return_id=NEW.id
         AND NOT EXISTS (
           SELECT 1 FROM public.stock_movements sm
           WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_return'
             AND sm.reference_id=NEW.id AND sm.reference_line_id=ri.id
             AND sm.product_id=ri.product_id AND sm.type='return_in'
             AND abs(sm.quantity-ri.quantity)<=0.000001
             AND abs(COALESCE((SELECT sum(a.quantity)
               FROM public.stock_movement_batch_allocations a
               WHERE a.stock_movement_id=sm.id AND a.direction='in'),0)-sm.quantity)<=0.000001
         )
     ) OR (
       SELECT count(*) FROM public.stock_movements sm
       WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_return'
         AND sm.reference_id=NEW.id AND sm.type='return_in'
     ) <> (
       SELECT count(*) FROM public.pos_return_items ri WHERE ri.return_id=NEW.id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد مرتجع POS دون قيد صحيح وحركة إرجاع وتخصيص دفعات لكل سطر';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_pos_return_posting_completion ON public.pos_returns;
CREATE TRIGGER trg_guard_pos_return_posting_completion
AFTER UPDATE OF is_posted,journal_entry_id ON public.pos_returns
FOR EACH ROW EXECUTE FUNCTION public.guard_pos_return_posting_completion_v1();

REVOKE ALL ON FUNCTION public.guard_pos_transaction_posting_completion_v1() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.guard_pos_return_posting_completion_v1() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.guard_pos_session_close_completion_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
BEGIN
  IF OLD.status='closed' AND (
       NEW.status IS DISTINCT FROM 'closed'
       OR NEW.closing_journal_entry_id IS DISTINCT FROM OLD.closing_journal_entry_id
       OR NEW.closing_operation_id IS DISTINCT FROM OLD.closing_operation_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إعادة فتح جلسة POS مغلقة؛ أنشئ جلسة جديدة';
  END IF;
  IF NEW.status IS DISTINCT FROM 'closed' OR OLD.status='closed' THEN
    RETURN NEW;
  END IF;

  IF NEW.closing_operation_id IS NULL
     OR NEW.actual_cash IS NULL OR NEW.expected_cash IS NULL
     OR NEW.cash_difference IS NULL
     OR abs((NEW.actual_cash-NEW.expected_cash)-NEW.cash_difference)>0.01 THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق جلسة POS دون سجل تسوية نقدية متطابق';
  END IF;

  IF abs(NEW.cash_difference)>0.01 THEN
    IF NEW.closing_journal_entry_id IS NULL
       OR COALESCE(NEW.cash_difference_entry_created,false)=false
       OR NOT EXISTS (
         SELECT 1 FROM public.journal_entries je
         WHERE je.id=NEW.closing_journal_entry_id
           AND je.company_id=NEW.company_id
           AND COALESCE(je.is_posted,false)
           AND NOT COALESCE(je.is_deleted,false)
           AND je.idempotency_key='pos-close:'||NEW.id::text
       ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='لا يمكن إغلاق جلسة ذات فرق نقدي دون قيد تسوية معتمد';
    END IF;
  ELSIF NEW.closing_journal_entry_id IS NOT NULL
     OR COALESCE(NEW.cash_difference_entry_created,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='جلسة بلا فرق نقدي لا يجوز أن تحمل قيد فروقات صندوق';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.pos_transactions t
    WHERE t.session_id=NEW.id AND t.status='completed'
      AND (COALESCE(t.is_posted,false)=false OR t.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=t.journal_entry_id AND je.company_id=NEW.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        ))
  ) OR EXISTS (
    SELECT 1 FROM public.pos_returns r
    WHERE r.session_id=NEW.id
      AND COALESCE(r.status,'completed') NOT IN ('cancelled','canceled','voided')
      AND (COALESCE(r.is_posted,false)=false OR r.journal_entry_id IS NULL
        OR NOT EXISTS (
          SELECT 1 FROM public.journal_entries je
          WHERE je.id=r.journal_entry_id AND je.company_id=NEW.company_id
            AND COALESCE(je.is_posted,false) AND NOT COALESCE(je.is_deleted,false)
        ))
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إغلاق جلسة POS قبل اكتمال ترحيل جميع المبيعات والمرتجعات';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_pos_session_close_completion ON public.pos_sessions;
CREATE TRIGGER trg_guard_pos_session_close_completion
AFTER UPDATE OF status,closing_journal_entry_id,closing_operation_id ON public.pos_sessions
FOR EACH ROW EXECUTE FUNCTION public.guard_pos_session_close_completion_v1();

REVOKE ALL ON FUNCTION public.guard_pos_session_close_completion_v1() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.guard_pos_transaction_void_completion_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_item_count integer;
  v_stock_count integer;
  v_reversal_count integer;
BEGIN
  IF OLD.is_voided=true AND (
       NEW.is_voided IS DISTINCT FROM true
       OR NEW.cancellation_journal_entry_id IS DISTINCT FROM OLD.cancellation_journal_entry_id
       OR NEW.cancellation_operation_id IS DISTINCT FROM OLD.cancellation_operation_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إعادة تفعيل معاملة POS ملغاة؛ أنشئ معاملة جديدة';
  END IF;
  IF NEW.is_voided IS DISTINCT FROM true OR OLD.is_voided=true THEN
    RETURN NEW;
  END IF;

  IF NEW.cancellation_operation_id IS NULL
     OR NEW.cancellation_journal_entry_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=NEW.cancellation_journal_entry_id
         AND je.company_id=NEW.company_id
         AND COALESCE(je.is_posted,false)
         AND NOT COALESCE(je.is_deleted,false)
         AND je.idempotency_key='pos-cancel:'||NEW.id::text
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء معاملة POS دون عملية وقيد عكسيين معتمدين';
  END IF;

  SELECT count(*) INTO v_item_count
  FROM public.pos_transaction_items WHERE transaction_id=NEW.id;
  SELECT count(*) INTO v_stock_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_transaction'
    AND sm.reference_id=NEW.id AND sm.type='sale_out';
  SELECT count(*) INTO v_reversal_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_transaction_cancellation'
    AND sm.reference_id=NEW.id AND sm.type='reversal_in'
    AND sm.reverses_movement_id IS NOT NULL;

  IF v_item_count=0 OR v_stock_count<>v_item_count OR v_reversal_count<>v_item_count
     OR EXISTS (
       SELECT 1 FROM public.pos_transaction_items i
       WHERE i.transaction_id=NEW.id
         AND NOT EXISTS (
           SELECT 1 FROM public.stock_movements sm
           WHERE sm.company_id=NEW.company_id AND sm.reference_type='pos_transaction'
             AND sm.reference_id=NEW.id AND sm.reference_line_id=i.id
             AND sm.product_id=i.product_id AND sm.type='sale_out'
             AND abs(sm.quantity-i.quantity)<=0.000001
             AND abs(COALESCE((SELECT sum(a.quantity)
               FROM public.stock_movement_batch_allocations a
               WHERE a.stock_movement_id=sm.id AND a.direction='out'),0)-sm.quantity)<=0.000001
             AND EXISTS (
               SELECT 1 FROM public.stock_movements rev
               WHERE rev.reverses_movement_id=sm.id
                 AND rev.company_id=NEW.company_id
                 AND rev.reference_type='pos_transaction_cancellation'
                 AND rev.reference_id=NEW.id AND rev.type='reversal_in'
                 AND abs(rev.quantity-sm.quantity)<=0.000001
                 AND abs(COALESCE((SELECT sum(a.quantity)
                   FROM public.stock_movement_batch_allocations a
                   WHERE a.stock_movement_id=rev.id AND a.direction='in'),0)-rev.quantity)<=0.000001
             )
         )
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء POS قبل عكس كل سطر وحركة وتخصيص دفعاته';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_pos_transaction_void_completion ON public.pos_transactions;
CREATE TRIGGER trg_guard_pos_transaction_void_completion
AFTER UPDATE OF is_voided,cancellation_journal_entry_id,cancellation_operation_id ON public.pos_transactions
FOR EACH ROW EXECUTE FUNCTION public.guard_pos_transaction_void_completion_v1();

REVOKE ALL ON FUNCTION public.guard_pos_transaction_void_completion_v1() FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.guard_document_return_cancellation_v1()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_item_count integer;
  v_stock_item_count integer;
  v_original_count integer;
  v_reversal_count integer;
  v_original_type text;
  v_reversal_type text;
  v_original_ref text;
  v_reversal_ref text;
BEGIN
  IF OLD.status IN ('cancelled','canceled','voided') AND (
       NEW.status NOT IN ('cancelled','canceled','voided')
       OR NEW.cancellation_journal_entry_id IS DISTINCT FROM OLD.cancellation_journal_entry_id
       OR NEW.cancellation_operation_id IS DISTINCT FROM OLD.cancellation_operation_id
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إعادة تفعيل مرتجع ملغى؛ أنشئ مستنداً جديداً';
  END IF;
  IF NEW.status NOT IN ('cancelled','canceled','voided')
     OR OLD.status IN ('cancelled','canceled','voided') THEN
    RETURN NEW;
  END IF;

  IF NEW.cancellation_operation_id IS NULL
     OR NEW.cancellation_journal_entry_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.journal_entries je
       WHERE je.id=NEW.cancellation_journal_entry_id
         AND je.company_id=NEW.company_id
         AND COALESCE(je.is_posted,false)
         AND NOT COALESCE(je.is_deleted,false)
         AND je.idempotency_key=CASE
           WHEN TG_TABLE_NAME='pos_returns' THEN 'pos-return-cancel:'||NEW.id::text
           WHEN TG_TABLE_NAME='sales_returns' THEN 'return-cancel:sales:'||NEW.id::text
           ELSE 'return-cancel:purchase:'||NEW.id::text
         END
     ) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد إلغاء المرتجع دون عملية وقيد عكسي معتمدين';
  END IF;

  IF TG_TABLE_NAME='sales_returns' THEN
    v_original_type:='return_in';
    v_reversal_type:='reversal_out';
    v_original_ref:='sales_return';
    v_reversal_ref:='sales_return_cancellation';
    SELECT count(*),count(*) FILTER(WHERE product_id IS NOT NULL)
      INTO v_item_count,v_stock_item_count
    FROM public.sales_return_items WHERE return_id=NEW.id;
  ELSIF TG_TABLE_NAME='purchase_returns' THEN
    v_original_type:='return_out';
    v_reversal_type:='reversal_in';
    v_original_ref:='purchase_return';
    v_reversal_ref:='purchase_return_cancellation';
    SELECT count(*),count(*) FILTER(WHERE product_id IS NOT NULL)
      INTO v_item_count,v_stock_item_count
    FROM public.purchase_return_items WHERE return_id=NEW.id;
  ELSE
    v_original_type:='return_in';
    v_reversal_type:='reversal_out';
    v_original_ref:='pos_return';
    v_reversal_ref:='pos_return_cancellation';
    SELECT count(*),count(*) FILTER(WHERE product_id IS NOT NULL)
      INTO v_item_count,v_stock_item_count
    FROM public.pos_return_items WHERE return_id=NEW.id;
  END IF;

  IF v_item_count=0 THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن إلغاء مرتجع بلا أسطر';
  END IF;

  SELECT count(*) INTO v_original_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
    AND sm.reference_id=NEW.id AND sm.type=v_original_type;
  SELECT count(*) INTO v_reversal_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_reversal_ref
    AND sm.reference_id=NEW.id AND sm.type=v_reversal_type
    AND sm.reverses_movement_id IS NOT NULL;

  IF v_original_count<>v_stock_item_count OR v_reversal_count<>v_stock_item_count THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن إلغاء المرتجع قبل عكس حركة مخزون كل سطر صنف';
  END IF;

  IF TG_TABLE_NAME='sales_returns' THEN
    IF EXISTS (
      SELECT 1 FROM public.sales_return_items ri
      WHERE ri.return_id=NEW.id AND ri.product_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.stock_movements sm
          WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
            AND sm.reference_id=NEW.id AND sm.reference_line_id=ri.id
            AND sm.product_id=ri.product_id AND sm.type=v_original_type
            AND abs(sm.quantity-ri.quantity)<=0.000001
            AND abs(COALESCE((SELECT sum(a.quantity)
              FROM public.stock_movement_batch_allocations a
              WHERE a.stock_movement_id=sm.id AND a.direction='in'),0)-sm.quantity)<=0.000001
            AND EXISTS (
              SELECT 1 FROM public.stock_movements rev
              WHERE rev.reverses_movement_id=sm.id
                AND rev.company_id=NEW.company_id
                AND rev.reference_type=v_reversal_ref
                AND rev.reference_id=NEW.id AND rev.type=v_reversal_type
                AND abs(rev.quantity-sm.quantity)<=0.000001
                AND abs(COALESCE((SELECT sum(a.quantity)
                  FROM public.stock_movement_batch_allocations a
                  WHERE a.stock_movement_id=rev.id AND a.direction='out'),0)-rev.quantity)<=0.000001
            )
        )
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='عكس دفعات مرتجع المبيعات غير مكتمل أو لا يطابق المصدر';
    END IF;
  ELSIF TG_TABLE_NAME='purchase_returns' THEN
    IF EXISTS (
      SELECT 1 FROM public.purchase_return_items ri
      WHERE ri.return_id=NEW.id AND ri.product_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.stock_movements sm
          WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
            AND sm.reference_id=NEW.id AND sm.reference_line_id=ri.id
            AND sm.product_id=ri.product_id AND sm.type=v_original_type
            AND abs(sm.quantity-ri.quantity)<=0.000001
            AND abs(COALESCE((SELECT sum(a.quantity)
              FROM public.stock_movement_batch_allocations a
              WHERE a.stock_movement_id=sm.id AND a.direction='out'),0)-sm.quantity)<=0.000001
            AND EXISTS (
              SELECT 1 FROM public.stock_movements rev
              WHERE rev.reverses_movement_id=sm.id
                AND rev.company_id=NEW.company_id
                AND rev.reference_type=v_reversal_ref
                AND rev.reference_id=NEW.id AND rev.type=v_reversal_type
                AND abs(rev.quantity-sm.quantity)<=0.000001
                AND abs(COALESCE((SELECT sum(a.quantity)
                  FROM public.stock_movement_batch_allocations a
                  WHERE a.stock_movement_id=rev.id AND a.direction='in'),0)-rev.quantity)<=0.000001
            )
        )
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='عكس دفعات مرتجع المشتريات غير مكتمل أو لا يطابق المصدر';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1 FROM public.pos_return_items ri
      WHERE ri.return_id=NEW.id AND ri.product_id IS NOT NULL
        AND NOT EXISTS (
          SELECT 1 FROM public.stock_movements sm
          WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
            AND sm.reference_id=NEW.id AND sm.reference_line_id=ri.id
            AND sm.product_id=ri.product_id AND sm.type=v_original_type
            AND abs(sm.quantity-ri.quantity)<=0.000001
            AND abs(COALESCE((SELECT sum(a.quantity)
              FROM public.stock_movement_batch_allocations a
              WHERE a.stock_movement_id=sm.id AND a.direction='in'),0)-sm.quantity)<=0.000001
            AND EXISTS (
              SELECT 1 FROM public.stock_movements rev
              WHERE rev.reverses_movement_id=sm.id
                AND rev.company_id=NEW.company_id
                AND rev.reference_type=v_reversal_ref
                AND rev.reference_id=NEW.id AND rev.type=v_reversal_type
                AND abs(rev.quantity-sm.quantity)<=0.000001
                AND abs(COALESCE((SELECT sum(a.quantity)
                  FROM public.stock_movement_batch_allocations a
                  WHERE a.stock_movement_id=rev.id AND a.direction='out'),0)-rev.quantity)<=0.000001
            )
        )
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='عكس دفعات مرتجع POS غير مكتمل أو لا يطابق المصدر';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_guard_sales_return_cancellation ON public.sales_returns;
CREATE TRIGGER trg_guard_sales_return_cancellation
AFTER UPDATE OF status,cancellation_journal_entry_id,cancellation_operation_id ON public.sales_returns
FOR EACH ROW EXECUTE FUNCTION public.guard_document_return_cancellation_v1();

DROP TRIGGER IF EXISTS trg_guard_purchase_return_cancellation ON public.purchase_returns;
CREATE TRIGGER trg_guard_purchase_return_cancellation
AFTER UPDATE OF status,cancellation_journal_entry_id,cancellation_operation_id ON public.purchase_returns
FOR EACH ROW EXECUTE FUNCTION public.guard_document_return_cancellation_v1();

DROP TRIGGER IF EXISTS trg_guard_pos_return_cancellation ON public.pos_returns;
CREATE TRIGGER trg_guard_pos_return_cancellation
AFTER UPDATE OF status,cancellation_journal_entry_id,cancellation_operation_id ON public.pos_returns
FOR EACH ROW EXECUTE FUNCTION public.guard_document_return_cancellation_v1();

REVOKE ALL ON FUNCTION public.guard_document_return_cancellation_v1() FROM PUBLIC,anon,authenticated;

COMMIT;
