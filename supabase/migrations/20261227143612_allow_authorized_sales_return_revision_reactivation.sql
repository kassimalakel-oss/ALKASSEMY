-- Permit the atomic sales-return revision RPC to replace a cancelled posting
-- only while its own authenticated operation is processing. Ordinary updates
-- can never reactivate a cancelled return.
DO $patch$
DECLARE
  v_definition text;
  v_patched text;
  v_old text := $old$
  IF OLD.status IN ('cancelled','canceled','voided') AND (
$old$;
  v_new text := $new$
  IF OLD.status IN ('cancelled','canceled','voided')
     AND NOT (
       TG_TABLE_NAME='sales_returns'
       AND NULLIF(current_setting('app.operation_id',true),'') IS NOT NULL
       AND EXISTS (
         SELECT 1
         FROM public.offline_operation_inbox oi
         WHERE oi.operation_id=NULLIF(current_setting('app.operation_id',true),'')::uuid
           AND oi.company_id=OLD.company_id
           AND oi.operation_type='sales_return.update'
           AND oi.status='processing'
           AND oi.created_by=auth.uid()
       )
     )
     AND (
$new$;
BEGIN
  SELECT pg_get_functiondef('public.guard_document_return_cancellation_v1()'::regprocedure)
  INTO v_definition;
  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'guard_document_return_cancellation_v1 not found';
  END IF;
  v_patched := replace(v_definition,v_old,v_new);
  IF v_patched=v_definition THEN
    IF position('oi.operation_type=''sales_return.update''' in v_definition)>0 THEN
      RETURN;
    END IF;
    RAISE EXCEPTION 'Could not install authorized sales-return revision guard';
  END IF;
  EXECUTE v_patched;
END;
$patch$;
