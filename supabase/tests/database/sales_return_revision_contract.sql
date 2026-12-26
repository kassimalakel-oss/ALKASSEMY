-- Read-only contract for sales-return revision reversal integrity.
DO $contract$
DECLARE v text;
BEGIN
  SELECT pg_get_functiondef('public.cancel_return_v1(text,uuid,text)'::regprocedure) INTO v;
  IF position('v_revision_mode' in v)=0
     OR position('sales_return.update' in v)=0
     OR position('sales_return_revision_cancel_operation_id' in v)=0 THEN
    RAISE EXCEPTION 'SALES_RETURN_REVISION_CONTRACT_FAILED: revision-scoped cancellation mode missing';
  END IF;
  IF position('CONTINUE;' in v)=0
     OR position('حركة عكسية سابقة غير متطابقة' in v)=0 THEN
    RAISE EXCEPTION 'SALES_RETURN_REVISION_CONTRACT_FAILED: matching prior stock reversals are not replay-safe';
  END IF;
  SELECT pg_get_functiondef('public.guard_document_return_cancellation_v1()'::regprocedure) INTO v;
  IF position('ri.id=sm.reference_line_id' in v)=0
     OR position('ri.id=orig.reference_line_id' in v)=0 THEN
    RAISE EXCEPTION 'SALES_RETURN_REVISION_CONTRACT_FAILED: cancellation guard does not scope counts to active revision lines';
  END IF;
  RAISE NOTICE 'SALES_RETURN_REVISION_CONTRACT: PASS';
END;
$contract$;