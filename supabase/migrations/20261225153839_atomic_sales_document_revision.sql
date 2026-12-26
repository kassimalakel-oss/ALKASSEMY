-- Atomic sales document revisions.
-- The original document identity is retained. Existing posting/cancellation RPCs are
-- composed inside this transaction so every reversal and repost rolls back together.
BEGIN;

-- Give each internal reversal its own id. Public cancellation calls retain
-- their deterministic per-document key; revisions are independently idempotent.
DO $patch_invoice_cancel$
DECLARE v_definition text; v_patched text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='cancel_sales_invoice_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_invoice_id uuid, p_reason text';
  IF v_definition IS NULL THEN RAISE EXCEPTION 'Sales invoice cancellation RPC was not found'; END IF;
  v_patched := replace(
    v_definition,
    '  )::uuid;' || chr(10) || '  v_payload_hash := md5(',
    '  )::uuid;' || chr(10) ||
    '  v_operation_id := COALESCE(NULLIF(current_setting(''app.sales_invoice_revision_cancel_operation_id'',true),'''')::uuid,v_operation_id);' || chr(10) ||
    '  v_payload_hash := md5('
  );
  IF v_patched=v_definition THEN RAISE EXCEPTION 'Could not add revision-scoped cancellation id to sales invoice RPC'; END IF;
  EXECUTE v_patched;
END;
$patch_invoice_cancel$;

DO $patch_return_cancel$
DECLARE v_definition text; v_patched text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='cancel_return_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_return_kind text, p_return_id uuid, p_reason text';
  IF v_definition IS NULL THEN RAISE EXCEPTION 'Return cancellation RPC was not found'; END IF;
  v_patched := replace(
    v_definition,
    '  )::uuid;' || chr(10) || '  v_payload_hash := md5(jsonb_build_object(',
    '  )::uuid;' || chr(10) ||
    '  v_cancel_operation_id := COALESCE(NULLIF(current_setting(''app.sales_return_revision_cancel_operation_id'',true),'''')::uuid,v_cancel_operation_id);' || chr(10) ||
    '  v_payload_hash := md5(jsonb_build_object('
  );
  IF v_patched=v_definition THEN RAISE EXCEPTION 'Could not add revision-scoped cancellation id to return RPC'; END IF;
  EXECUTE v_patched;
END;
$patch_return_cancel$;

DO $patch_invoice_reversal_history$
DECLARE v_definition text; v_patched text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='cancel_sales_invoice_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_invoice_id uuid, p_reason text';
  v_patched := replace(
    v_definition,
    'IF EXISTS (' || chr(10) ||
    '      SELECT 1' || chr(10) ||
    '      FROM public.stock_movements reversal' || chr(10) ||
    '      WHERE reversal.reverses_movement_id = v_movement.id' || chr(10) ||
    '    ) THEN' || chr(10) ||
    '      RAISE EXCEPTION USING ERRCODE = ''40001'',' || chr(10) ||
    '        MESSAGE = ''CONFLICT: توجد حركة عكسية سابقة لإحدى حركات الفاتورة'';' || chr(10) ||
    '    END IF;',
    'IF EXISTS (' || chr(10) ||
    '      SELECT 1 FROM public.stock_movements reversal' || chr(10) ||
    '      WHERE reversal.reverses_movement_id=v_movement.id' || chr(10) ||
    '    ) THEN' || chr(10) ||
    '      IF NOT EXISTS (' || chr(10) ||
    '        SELECT 1 FROM public.stock_movements reversal' || chr(10) ||
    '        WHERE reversal.reverses_movement_id=v_movement.id' || chr(10) ||
    '          AND reversal.type=''reversal_in''' || chr(10) ||
    '          AND reversal.quantity=v_movement.quantity' || chr(10) ||
    '          AND reversal.reference_id=p_invoice_id' || chr(10) ||
    '          AND reversal.reference_type=''sale_cancellation''' || chr(10) ||
    '      ) THEN' || chr(10) ||
    '        RAISE EXCEPTION USING ERRCODE=''40001'', MESSAGE=''CONFLICT: حركة عكسية سابقة غير متطابقة لفاتورة البيع'';' || chr(10) ||
    '      END IF;' || chr(10) ||
    '      CONTINUE;' || chr(10) ||
    '    END IF;'
  );
  IF v_patched=v_definition THEN RAISE EXCEPTION 'Could not make sales invoice reversal replay-safe'; END IF;
  EXECUTE v_patched;
END;
$patch_invoice_reversal_history$;

DO $patch_return_reversal_history$
DECLARE v_definition text; v_patched text;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.proname='cancel_return_v1'
    AND pg_get_function_identity_arguments(p.oid)='p_return_kind text, p_return_id uuid, p_reason text';
  v_patched := replace(
    v_definition,
    'IF EXISTS (' || chr(10) ||
    '      SELECT 1 FROM public.stock_movements r' || chr(10) ||
    '      WHERE r.reverses_movement_id=v_movement.id' || chr(10) ||
    '    ) THEN' || chr(10) ||
    '      RAISE EXCEPTION USING ERRCODE=''40001'',' || chr(10) ||
    '        MESSAGE=''CONFLICT: توجد حركة عكسية سابقة لأحد أسطر المرتجع'';' || chr(10) ||
    '    END IF;',
    'IF EXISTS (' || chr(10) ||
    '      SELECT 1 FROM public.stock_movements r' || chr(10) ||
    '      WHERE r.reverses_movement_id=v_movement.id' || chr(10) ||
    '    ) THEN' || chr(10) ||
    '      IF NOT EXISTS (' || chr(10) ||
    '        SELECT 1 FROM public.stock_movements r' || chr(10) ||
    '        WHERE r.reverses_movement_id=v_movement.id' || chr(10) ||
    '          AND r.type=v_reversal_type AND r.quantity=v_movement.quantity' || chr(10) ||
    '          AND r.reference_id=p_return_id AND r.reference_type=''sales_return_cancellation''' || chr(10) ||
    '      ) THEN' || chr(10) ||
    '        RAISE EXCEPTION USING ERRCODE=''40001'', MESSAGE=''CONFLICT: حركة عكسية سابقة غير متطابقة لمرتجع المبيعات'';' || chr(10) ||
    '      END IF;' || chr(10) ||
    '      CONTINUE;' || chr(10) ||
    '    END IF;'
  );
  IF v_patched=v_definition THEN RAISE EXCEPTION 'Could not make sales return reversal replay-safe'; END IF;
  EXECUTE v_patched;
END;
$patch_return_reversal_history$;

-- Preserve the exact line snapshots before replacing the active line set.
CREATE TABLE IF NOT EXISTS public.financial_document_revision_lines (
  revision_line_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  company_id uuid NOT NULL,
  branch_id uuid,
  document_type text NOT NULL CHECK (document_type IN ('sales_invoice','sales_return')),
  document_id uuid NOT NULL,
  operation_id uuid NOT NULL,
  original_line_id uuid NOT NULL,
  line_data jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS financial_document_revision_lines_lookup_idx
  ON public.financial_document_revision_lines(company_id,document_type,document_id,revision_line_id);
DROP TRIGGER IF EXISTS trg_financial_revision_lines_no_mutation
  ON public.financial_document_revision_lines;
CREATE TRIGGER trg_financial_revision_lines_no_mutation
  BEFORE UPDATE OR DELETE ON public.financial_document_revision_lines
  FOR EACH ROW EXECUTE FUNCTION public.reject_financial_revision_mutation();
DROP TRIGGER IF EXISTS trg_financial_revision_lines_no_truncate
  ON public.financial_document_revision_lines;
CREATE TRIGGER trg_financial_revision_lines_no_truncate
  BEFORE TRUNCATE ON public.financial_document_revision_lines
  FOR EACH STATEMENT EXECUTE FUNCTION public.reject_financial_revision_mutation();

CREATE OR REPLACE FUNCTION public.sync_sales_invoice_update_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_invoice_id uuid;
  v_expected_version integer;
  v_old public.sales_invoices%ROWTYPE;
  v_new public.sales_invoices%ROWTYPE;
  v_existing record;
  v_company_id uuid;
  v_payload_hash text;
  v_repost_hash text;
  v_repost_operation_id uuid;
  v_cancel_operation_id uuid;
  v_cancel jsonb;
  v_repost jsonb;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لتعديل فاتورة البيع';
  END IF;
  IF p_operation_id IS NULL OR jsonb_typeof(p_payload)<>'object'
     OR jsonb_typeof(p_payload->'header')<>'object'
     OR jsonb_typeof(p_payload->'items')<>'array'
     OR jsonb_array_length(p_payload->'items')=0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات تعديل فاتورة البيع غير صالحة';
  END IF;
  v_invoice_id := NULLIF(p_payload->>'invoice_id','')::uuid;
  v_expected_version := NULLIF(p_payload->>'expected_version','')::integer;
  IF v_invoice_id IS NULL OR v_expected_version IS NULL OR v_expected_version<1 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='معرّف الفاتورة والإصدار المتوقع مطلوبان';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('sales-invoice-update:'||v_invoice_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended('sales-invoice-update-operation:'||p_operation_id::text,0));
  PERFORM set_config('app.operation_id',p_operation_id::text,true);

  SELECT * INTO v_old FROM public.sales_invoices WHERE id=v_invoice_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='فاتورة البيع المطلوب تعديلها غير موجودة';
  END IF;
  v_company_id := v_old.company_id;

  SELECT * INTO v_existing FROM public.offline_operation_inbox
   WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_company_id
       OR v_existing.operation_type<>'sales_invoice.update'
       OR v_existing.payload_hash IS DISTINCT FROM v_payload_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف تعديل فاتورة البيع مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تعديل فاتورة البيع قيد المعالجة';
  END IF;

  IF v_old.document_version IS DISTINCT FROM v_expected_version THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE=format('STALE_DOCUMENT_VERSION: الإصدار الحالي %s والإصدار المرسل %s',v_old.document_version,v_expected_version);
  END IF;
  IF NOT COALESCE(v_old.is_posted,false) OR v_old.journal_entry_id IS NULL
     OR v_old.status NOT IN ('confirmed','completed','posted') THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يمكن تعديل فاتورة بيع غير مرحلة بهذا المسار';
  END IF;
  PERFORM si.id FROM public.sales_invoice_items si
   WHERE si.invoice_id=v_invoice_id ORDER BY si.id FOR UPDATE;

  -- A revision must not invalidate external allocations or source-linked returns.
  IF EXISTS (SELECT 1 FROM public.sales_returns r
      WHERE COALESCE(r.original_invoice_id,r.invoice_id)=v_invoice_id) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يمكن تعديل فاتورة بيع لها مرتجعات مرتبطة، حتى إن كانت ملغاة؛ احتفظ بمرجع سطور المصدر';
  END IF;
  IF to_regclass('public.payment_vouchers') IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.payment_vouchers pv
      WHERE COALESCE(to_jsonb(pv)->>'source_document_id',to_jsonb(pv)->>'invoice_id')=v_invoice_id::text
        AND COALESCE(to_jsonb(pv)->>'source_document_type','sales_invoice')='sales_invoice'
        AND lower(COALESCE(to_jsonb(pv)->>'status','posted')) NOT IN ('cancelled','canceled','rejected')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يمكن تعديل فاتورة بيع مرتبطة بسند قبض أو تخصيص مالي';
  END IF;
  IF to_regclass('public.receipt_vouchers') IS NOT NULL AND EXISTS (
      SELECT 1 FROM public.receipt_vouchers rv
      WHERE COALESCE(to_jsonb(rv)->>'source_document_id',to_jsonb(rv)->>'invoice_id')=v_invoice_id::text
        AND COALESCE(to_jsonb(rv)->>'source_document_type','sales_invoice')='sales_invoice'
        AND lower(COALESCE(to_jsonb(rv)->>'status','posted')) NOT IN ('cancelled','canceled','rejected')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يمكن تعديل فاتورة بيع مرتبطة بسند قبض';
  END IF;

  IF NULLIF(p_payload->'header'->>'company_id','')::uuid IS DISTINCT FROM v_old.company_id
     OR NULLIF(p_payload->'header'->>'created_by','')::uuid IS DISTINCT FROM v_actor THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يسمح بتغيير الشركة المالكة أو منشئ فاتورة البيع أثناء التعديل';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES(p_operation_id,v_company_id,'sales_invoice.update',v_payload_hash,'processing',v_actor);

  -- The established cancellation RPC reverses the original journal, stock and
  -- customer statement. The established create RPC recomputes and posts the new
  -- sale. Both execute in this outer transaction, not as separate commits.
  v_repost_hash := md5('sales-invoice-update-repost:'||p_operation_id::text);
  v_repost_operation_id := (substr(v_repost_hash,1,8)||'-'||substr(v_repost_hash,9,4)||'-'||substr(v_repost_hash,13,4)||'-'||substr(v_repost_hash,17,4)||'-'||substr(v_repost_hash,21,12))::uuid;
  v_repost_hash := md5('sales-invoice-update-cancel:'||p_operation_id::text);
  v_cancel_operation_id := (substr(v_repost_hash,1,8)||'-'||substr(v_repost_hash,9,4)||'-'||substr(v_repost_hash,13,4)||'-'||substr(v_repost_hash,17,4)||'-'||substr(v_repost_hash,21,12))::uuid;
  PERFORM set_config('app.sales_invoice_revision_cancel_operation_id',v_cancel_operation_id::text,true);
  v_cancel := public.cancel_sales_invoice_v1(v_invoice_id,'مراجعة ذرية لفاتورة البيع');
  PERFORM set_config('app.sales_invoice_revision_cancel_operation_id','',true);
  IF COALESCE((v_cancel->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل عكس آثار فاتورة البيع قبل إعادة ترحيلها';
  END IF;

  INSERT INTO public.financial_document_revision_lines(
    company_id,branch_id,document_type,document_id,operation_id,original_line_id,line_data
  )
  SELECT v_company_id,v_old.branch_id,'sales_invoice',v_invoice_id,p_operation_id,si.id,to_jsonb(si)
  FROM public.sales_invoice_items si WHERE si.invoice_id=v_invoice_id ORDER BY si.id;
  UPDATE public.stock_movements SET reference_line_id=NULL
   WHERE reference_id=v_invoice_id AND reference_type IN ('sale','sale_cancellation')
     AND reference_line_id IN (SELECT id FROM public.sales_invoice_items WHERE invoice_id=v_invoice_id);
  DELETE FROM public.sales_invoice_items WHERE invoice_id=v_invoice_id;

  v_repost := public.sync_sales_invoice_create_v1(
    v_repost_operation_id,
    jsonb_build_object('header',p_payload->'header','items',p_payload->'items')
  );
  IF COALESCE((v_repost->>'success')::boolean,false) IS NOT TRUE
     OR NULLIF(v_repost->>'invoice_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إعادة ترحيل فاتورة البيع المعدلة';
  END IF;

  SELECT * INTO v_new FROM public.sales_invoices
   WHERE id=(v_repost->>'invoice_id')::uuid FOR UPDATE;
  IF NOT FOUND OR v_new.id=v_invoice_id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='تعذر إنشاء نسخة الترحيل الجديدة لفاتورة البيع';
  END IF;

  UPDATE public.sales_invoice_items SET invoice_id=v_invoice_id WHERE invoice_id=v_new.id;
  UPDATE public.stock_movements SET reference_id=v_invoice_id
   WHERE reference_id=v_new.id AND reference_type='sale';
  UPDATE public.party_transactions SET reference_id=v_invoice_id
   WHERE reference_id=v_new.id AND reference_type='sales_invoice'
     AND reference_number=v_new.invoice_number;

  DELETE FROM public.sales_invoices WHERE id=v_new.id;

  UPDATE public.sales_invoices old SET
    invoice_number=v_new.invoice_number,
    date=v_new.date,due_date=v_new.due_date,customer_id=v_new.customer_id,party_id=v_new.party_id,
    branch_id=v_new.branch_id,warehouse_id=v_new.warehouse_id,
    subtotal=v_new.subtotal,discount_amount=v_new.discount_amount,discount_percent=v_new.discount_percent,
    bonus_amount=v_new.bonus_amount,bonus_percent=v_new.bonus_percent,
    tax_amount=v_new.tax_amount,tax_rate=v_new.tax_rate,total_amount=v_new.total_amount,
    paid_amount=v_new.paid_amount,remaining_amount=v_new.remaining_amount,
    currency=v_new.currency,currency_code=v_new.currency_code,exchange_rate=v_new.exchange_rate,
    exchange_rate_snapshot=v_new.exchange_rate_snapshot,base_currency_code=v_new.base_currency_code,
    original_currency_code=v_new.original_currency_code,original_amount=v_new.original_amount,
    base_currency_amount=v_new.base_currency_amount,status='confirmed',
    payment_status=v_new.payment_status,payment_method=v_new.payment_method,notes=v_new.notes,
    period_id=v_new.period_id,cash_box_id=v_new.cash_box_id,cost_center_id=v_new.cost_center_id,
    is_posted=true,posted_by=v_new.posted_by,posted_at=v_new.posted_at,
    journal_entry_id=v_new.journal_entry_id,posting_error=NULL,
    cancelled_at=NULL,cancelled_by=NULL,cancellation_journal_entry_id=NULL,
    cancellation_operation_id=NULL,cancellation_reason=NULL,updated_at=now()
  WHERE old.id=v_invoice_id AND old.company_id=v_company_id;

  SELECT * INTO v_old FROM public.sales_invoices WHERE id=v_invoice_id;
  v_result := jsonb_build_object(
    'success',true,'invoice_id',v_invoice_id,'document_id',v_invoice_id,
    'invoice_number',v_old.invoice_number,'document_number',v_old.invoice_number,
    'journal_entry_id',v_old.journal_entry_id,
    'document_version',v_old.document_version,'duplicate',false,
    'reversal_journal_entry_id',v_cancel->>'cancellation_journal_entry_id'
  );
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
   WHERE operation_id=p_operation_id;
  RETURN v_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.sync_sales_return_update_v1(
  p_operation_id uuid,
  p_payload jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','pg_temp'
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_return_id uuid;
  v_invoice_id uuid;
  v_expected_version integer;
  v_old public.sales_returns%ROWTYPE;
  v_new public.sales_returns%ROWTYPE;
  v_invoice public.sales_invoices%ROWTYPE;
  v_existing record;
  v_payload_hash text;
  v_repost_hash text;
  v_repost_operation_id uuid;
  v_cancel_operation_id uuid;
  v_cancel jsonb;
  v_repost jsonb;
  v_result jsonb;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='يجب تسجيل الدخول لتعديل مرتجع المبيعات';
  END IF;
  IF p_operation_id IS NULL OR jsonb_typeof(p_payload)<>'object'
     OR jsonb_typeof(p_payload->'header')<>'object'
     OR jsonb_typeof(p_payload->'items')<>'array'
     OR jsonb_array_length(p_payload->'items')=0 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='بيانات تعديل مرتجع المبيعات غير صالحة';
  END IF;
  v_return_id := NULLIF(p_payload->>'return_id','')::uuid;
  v_invoice_id := NULLIF(p_payload->>'original_invoice_id','')::uuid;
  v_expected_version := NULLIF(p_payload->>'expected_version','')::integer;
  IF v_return_id IS NULL OR v_invoice_id IS NULL OR v_expected_version IS NULL OR v_expected_version<1 THEN
    RAISE EXCEPTION USING ERRCODE='22023', MESSAGE='معرّف المرتجع والفاتورة والإصدار المتوقع مطلوبة';
  END IF;

  v_payload_hash := md5(p_payload::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('sales-return-update:'||v_return_id::text,0));
  PERFORM pg_advisory_xact_lock(hashtextextended('sales-return-update-operation:'||p_operation_id::text,0));
  PERFORM set_config('app.operation_id',p_operation_id::text,true);

  SELECT * INTO v_old FROM public.sales_returns WHERE id=v_return_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002', MESSAGE='مرتجع المبيعات غير موجود'; END IF;
  SELECT * INTO v_invoice FROM public.sales_invoices WHERE id=v_invoice_id FOR UPDATE;
  IF NOT FOUND OR v_invoice.company_id IS DISTINCT FROM v_old.company_id
     OR NOT COALESCE(v_invoice.is_posted,false)
     OR v_invoice.status NOT IN ('confirmed','completed','posted') THEN
    RAISE EXCEPTION USING ERRCODE='23503', MESSAGE='فاتورة البيع الأصلية غير صالحة لتعديل المرتجع';
  END IF;
  PERFORM sri.id FROM public.sales_return_items sri
   WHERE sri.return_id=v_return_id ORDER BY sri.id FOR UPDATE;

  SELECT * INTO v_existing FROM public.offline_operation_inbox
   WHERE operation_id=p_operation_id FOR UPDATE;
  IF FOUND THEN
    IF v_existing.company_id IS DISTINCT FROM v_old.company_id
       OR v_existing.operation_type<>'sales_return.update'
       OR v_existing.payload_hash IS DISTINCT FROM v_payload_hash
       OR v_existing.created_by IS DISTINCT FROM v_actor THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='CONFLICT: معرّف تعديل المرتجع مستخدم ببيانات مختلفة';
    END IF;
    IF v_existing.status='completed' AND v_existing.result IS NOT NULL THEN
      RETURN jsonb_set(v_existing.result,'{duplicate}','true'::jsonb,true);
    END IF;
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تعديل المرتجع قيد المعالجة';
  END IF;
  IF v_old.document_version IS DISTINCT FROM v_expected_version THEN
    RAISE EXCEPTION USING ERRCODE='40001',
      MESSAGE=format('STALE_DOCUMENT_VERSION: الإصدار الحالي %s والإصدار المرسل %s',v_old.document_version,v_expected_version);
  END IF;
  IF v_old.status='cancelled' OR v_old.journal_entry_id IS NULL
     OR v_old.original_invoice_id IS DISTINCT FROM v_invoice_id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='المرتجع غير مرحّل أو لا يطابق الفاتورة الأصلية';
  END IF;
  IF NULLIF(p_payload->'header'->>'created_by','')::uuid IS DISTINCT FROM v_actor
     OR NULLIF(p_payload->'header'->>'company_id','')::uuid IS DISTINCT FROM v_old.company_id
     OR NULLIF(p_payload->'header'->>'original_invoice_id','')::uuid IS DISTINCT FROM v_invoice_id
     OR NULLIF(p_payload->'header'->>'party_id','')::uuid IS DISTINCT FROM v_old.party_id
     OR NULLIF(p_payload->'header'->>'warehouse_id','')::uuid IS DISTINCT FROM v_old.warehouse_id
     OR NULLIF(p_payload->'header'->>'branch_id','')::uuid IS DISTINCT FROM v_old.branch_id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='لا يسمح تعديل المرتجع بتغيير الشركة أو الفاتورة الأصلية أو العميل أو الفرع أو المستودع';
  END IF;

  INSERT INTO public.offline_operation_inbox(
    operation_id,company_id,operation_type,payload_hash,status,created_by
  ) VALUES(p_operation_id,v_old.company_id,'sales_return.update',v_payload_hash,'processing',v_actor);

  v_repost_hash := md5('sales-return-update-repost:'||p_operation_id::text);
  v_repost_operation_id := (substr(v_repost_hash,1,8)||'-'||substr(v_repost_hash,9,4)||'-'||substr(v_repost_hash,13,4)||'-'||substr(v_repost_hash,17,4)||'-'||substr(v_repost_hash,21,12))::uuid;
  v_repost_hash := md5('sales-return-update-cancel:'||p_operation_id::text);
  v_cancel_operation_id := (substr(v_repost_hash,1,8)||'-'||substr(v_repost_hash,9,4)||'-'||substr(v_repost_hash,13,4)||'-'||substr(v_repost_hash,17,4)||'-'||substr(v_repost_hash,21,12))::uuid;
  PERFORM set_config('app.sales_return_revision_cancel_operation_id',v_cancel_operation_id::text,true);
  v_cancel := public.cancel_return_v1('sales',v_return_id,'مراجعة ذرية لمرتجع المبيعات');
  PERFORM set_config('app.sales_return_revision_cancel_operation_id','',true);
  IF COALESCE((v_cancel->>'success')::boolean,false) IS NOT TRUE THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل عكس آثار المرتجع قبل إعادة ترحيله';
  END IF;

  INSERT INTO public.financial_document_revision_lines(
    company_id,branch_id,document_type,document_id,operation_id,original_line_id,line_data
  )
  SELECT v_old.company_id,v_old.branch_id,'sales_return',v_return_id,p_operation_id,sri.id,to_jsonb(sri)
  FROM public.sales_return_items sri WHERE sri.return_id=v_return_id ORDER BY sri.id;
  UPDATE public.stock_movements SET reference_line_id=NULL
   WHERE reference_id=v_return_id
     AND reference_type IN ('sales_return','sales_return_cancellation')
     AND reference_line_id IN (SELECT id FROM public.sales_return_items WHERE return_id=v_return_id);
  DELETE FROM public.sales_return_items WHERE return_id=v_return_id;

  v_repost := public.sync_sales_return_create_v1(
    v_repost_operation_id,
    jsonb_build_object('header',p_payload->'header','items',p_payload->'items')
  );
  IF COALESCE((v_repost->>'success')::boolean,false) IS NOT TRUE
     OR NULLIF(v_repost->>'return_id','') IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='P0001', MESSAGE='فشل إعادة ترحيل مرتجع المبيعات المعدل';
  END IF;

  SELECT * INTO v_new FROM public.sales_returns
   WHERE id=(v_repost->>'return_id')::uuid FOR UPDATE;
  IF NOT FOUND OR v_new.id=v_return_id THEN
    RAISE EXCEPTION USING ERRCODE='23514', MESSAGE='تعذر إنشاء نسخة الترحيل الجديدة للمرتجع';
  END IF;

  UPDATE public.sales_return_items SET return_id=v_return_id WHERE return_id=v_new.id;
  UPDATE public.stock_movements SET reference_id=v_return_id
   WHERE reference_id=v_new.id AND reference_type='sales_return';
  UPDATE public.party_transactions SET reference_id=v_return_id
   WHERE reference_id=v_new.id AND reference_type='sales_return'
     AND reference_number=v_new.return_number;

  DELETE FROM public.sales_returns WHERE id=v_new.id;

  UPDATE public.sales_returns old SET
    (company_id,customer_id,invoice_id,original_invoice_id,return_number,date,return_date,
     subtotal,tax_amount,total,notes,created_by,bonus_amount,currency,exchange_rate,
     party_id,period_id,cash_box_id,warehouse_id,branch_id,discount_amount,total_amount,
     reason,status,journal_entry_id,cancellation_operation_id,cancellation_journal_entry_id,
     cancelled_at,cancelled_by,cancellation_reason,updated_at)
  = (v_new.company_id,v_new.customer_id,v_new.invoice_id,v_new.original_invoice_id,
     v_new.return_number,v_new.date,v_new.return_date,v_new.subtotal,v_new.tax_amount,
     v_new.total,v_new.notes,v_new.created_by,v_new.bonus_amount,v_new.currency,
     v_new.exchange_rate,v_new.party_id,v_new.period_id,v_new.cash_box_id,v_new.warehouse_id,
     v_new.branch_id,v_new.discount_amount,v_new.total_amount,v_new.reason,'completed',
     v_new.journal_entry_id,NULL,NULL,NULL,NULL,NULL,now())
  WHERE old.id=v_return_id AND old.company_id=v_old.company_id;

  SELECT * INTO v_old FROM public.sales_returns WHERE id=v_return_id;
  v_result := jsonb_build_object(
    'success',true,'return_id',v_return_id,'document_id',v_return_id,
    'return_number',v_old.return_number,'document_number',v_old.return_number,
    'journal_entry_id',v_old.journal_entry_id,'document_version',v_old.document_version,
    'duplicate',false,'reversal_journal_entry_id',v_cancel->>'cancellation_journal_entry_id'
  );
  UPDATE public.offline_operation_inbox SET status='completed',result=v_result,completed_at=now()
   WHERE operation_id=p_operation_id;
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_sales_invoice_update_v1(uuid,jsonb) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.sync_sales_return_update_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.sync_sales_invoice_update_v1(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sync_sales_return_update_v1(uuid,jsonb) TO authenticated;

COMMIT;
