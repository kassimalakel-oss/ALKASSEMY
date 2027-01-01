-- Keep sales-return revisions active while reversing prior postings, and validate only active-line stock movements.
BEGIN;

DO $patch_cancel$
DECLARE d text; p text;
  marker text := '  v_payload_hash := md5(jsonb_build_object(';
  guard text := $g$
  v_revision_mode := p_return_kind='sales' AND EXISTS (
    SELECT 1 FROM public.offline_operation_inbox oi
    WHERE oi.operation_id=NULLIF(current_setting('app.operation_id',true),'')::uuid
      AND oi.company_id=v_company_id AND oi.operation_type='sales_return.update'
      AND oi.status='processing' AND oi.created_by=v_actor
      AND NULLIF(current_setting('app.sales_return_revision_cancel_operation_id',true),'')::uuid =
        (substr(md5('sales-return-update-cancel:'||current_setting('app.operation_id',true)),1,8)||'-'||
         substr(md5('sales-return-update-cancel:'||current_setting('app.operation_id',true)),9,4)||'-'||
         substr(md5('sales-return-update-cancel:'||current_setting('app.operation_id',true)),13,4)||'-'||
         substr(md5('sales-return-update-cancel:'||current_setting('app.operation_id',true)),17,4)||'-'||
         substr(md5('sales-return-update-cancel:'||current_setting('app.operation_id',true)),21,12))::uuid
  );
  IF v_revision_mode THEN
    v_cancel_operation_id := NULLIF(current_setting('app.sales_return_revision_cancel_operation_id',true),'')::uuid;
  END IF;
$g$;
  old_status text := $o$
  IF p_return_kind='sales' THEN
    UPDATE public.sales_returns SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
      updated_at=now()
    WHERE id=p_return_id AND company_id=v_company_id
      AND cancellation_operation_id IS NULL;
  ELSE
    UPDATE public.purchase_returns SET status='cancelled',
      cancellation_operation_id=v_cancel_operation_id,
      cancellation_journal_entry_id=v_reversal_journal_id,
      cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
      updated_at=now()
    WHERE id=p_return_id AND company_id=v_company_id
      AND cancellation_operation_id IS NULL;
  END IF;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة المرتجع أثناء الإلغاء؛ أعد المحاولة';
  END IF;
$o$;
  new_status text := $n$
  IF NOT v_revision_mode THEN
    IF p_return_kind='sales' THEN
      UPDATE public.sales_returns SET status='cancelled',
        cancellation_operation_id=v_cancel_operation_id,
        cancellation_journal_entry_id=v_reversal_journal_id,
        cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
        updated_at=now()
      WHERE id=p_return_id AND company_id=v_company_id
        AND cancellation_operation_id IS NULL;
    ELSE
      UPDATE public.purchase_returns SET status='cancelled',
        cancellation_operation_id=v_cancel_operation_id,
        cancellation_journal_entry_id=v_reversal_journal_id,
        cancelled_at=now(),cancelled_by=v_actor,cancellation_reason=v_reason,
        updated_at=now()
      WHERE id=p_return_id AND company_id=v_company_id
        AND cancellation_operation_id IS NULL;
    END IF;
    IF NOT FOUND THEN
      RAISE EXCEPTION USING ERRCODE='40001', MESSAGE='تغيرت حالة المرتجع أثناء الإلغاء؛ أعد المحاولة';
    END IF;
  END IF;
$n$;
  old_rev text := $o$
    IF EXISTS (
      SELECT 1 FROM public.stock_movements r
      WHERE r.reverses_movement_id=v_movement.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE='40001',
        MESSAGE='CONFLICT: توجد حركة عكسية سابقة لأحد أسطر المرتجع';
    END IF;
$o$;
  new_rev text := $n$
    IF EXISTS (
      SELECT 1 FROM public.stock_movements r
      WHERE r.reverses_movement_id=v_movement.id
    ) THEN
      IF (SELECT count(*) FROM public.stock_movements r
          WHERE r.reverses_movement_id=v_movement.id) <> 1
         OR NOT EXISTS (
          SELECT 1 FROM public.stock_movements r
          WHERE r.reverses_movement_id=v_movement.id
            AND r.type=v_reversal_type
            AND abs(r.quantity-v_movement.quantity)<=0.000001
            AND r.reference_id=p_return_id
            AND r.reference_type=CASE WHEN p_return_kind='sales'
              THEN 'sales_return_cancellation' ELSE 'purchase_return_cancellation' END
            AND abs(COALESCE((
              SELECT sum(a.quantity) FROM public.stock_movement_batch_allocations a
              WHERE a.stock_movement_id=r.id
                AND a.direction=CASE WHEN v_direction='in' THEN 'out' ELSE 'in' END
            ),0)-r.quantity)<=0.000001
         ) THEN
        RAISE EXCEPTION USING ERRCODE='40001',
          MESSAGE='CONFLICT: حركة عكسية سابقة غير متطابقة لأحد أسطر المرتجع';
      END IF;
      CONTINUE;
    END IF;
$n$;
BEGIN
  SELECT pg_get_functiondef('public.cancel_return_v1(text,uuid,text)'::regprocedure) INTO d;
  IF d IS NULL THEN RAISE EXCEPTION 'cancel_return_v1 not found'; END IF;
  p:=replace(d,'  v_party_reversal_count integer;','  v_party_reversal_count integer;'||chr(10)||'  v_revision_mode boolean := false;');
  IF p=d THEN RAISE EXCEPTION 'revision state insertion failed'; END IF; d:=p;
  p:=replace(d,marker,guard||chr(10)||marker);
  IF p=d THEN RAISE EXCEPTION 'revision authorization insertion failed'; END IF; d:=p;
  p:=replace(d,old_status,new_status);
  IF p=d THEN RAISE EXCEPTION 'revision status block replacement failed'; END IF; d:=p;
  p:=replace(d,old_rev,new_rev);
  IF p=d THEN RAISE EXCEPTION 'idempotent reversal block replacement failed'; END IF;
  EXECUTE p;
END;
$patch_cancel$;

DO $patch_guard$
DECLARE d text; p text;
  old_counts text := $o$
  SELECT count(*) INTO v_original_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
    AND sm.reference_id=NEW.id AND sm.type=v_original_type;
  SELECT count(*) INTO v_reversal_count
  FROM public.stock_movements sm
  WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_reversal_ref
    AND sm.reference_id=NEW.id AND sm.type=v_reversal_type
    AND sm.reverses_movement_id IS NOT NULL;
$o$;
  new_counts text := $n$
  IF TG_TABLE_NAME='sales_returns' THEN
    SELECT count(*) INTO v_original_count
    FROM public.stock_movements sm
    JOIN public.sales_return_items ri
      ON ri.id=sm.reference_line_id AND ri.return_id=NEW.id AND ri.product_id=sm.product_id
    WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
      AND sm.reference_id=NEW.id AND sm.type=v_original_type;
    SELECT count(*) INTO v_reversal_count
    FROM public.stock_movements rev
    JOIN public.stock_movements orig ON orig.id=rev.reverses_movement_id
    JOIN public.sales_return_items ri
      ON ri.id=orig.reference_line_id AND ri.return_id=NEW.id AND ri.product_id=orig.product_id
    WHERE rev.company_id=NEW.company_id AND rev.reference_type=v_reversal_ref
      AND rev.reference_id=NEW.id AND rev.type=v_reversal_type
      AND rev.reverses_movement_id IS NOT NULL;
  ELSE
    SELECT count(*) INTO v_original_count
    FROM public.stock_movements sm
    WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_original_ref
      AND sm.reference_id=NEW.id AND sm.type=v_original_type;
    SELECT count(*) INTO v_reversal_count
    FROM public.stock_movements sm
    WHERE sm.company_id=NEW.company_id AND sm.reference_type=v_reversal_ref
      AND sm.reference_id=NEW.id AND sm.type=v_reversal_type
      AND sm.reverses_movement_id IS NOT NULL;
  END IF;
$n$;
BEGIN
  SELECT pg_get_functiondef('public.guard_document_return_cancellation_v1()'::regprocedure) INTO d;
  IF d IS NULL THEN RAISE EXCEPTION 'guard_document_return_cancellation_v1 not found'; END IF;
  p:=replace(d,old_counts,new_counts);
  IF p=d THEN RAISE EXCEPTION 'active-revision cancellation counts patch failed'; END IF;
  EXECUTE p;
END;
$patch_guard$;

COMMIT;