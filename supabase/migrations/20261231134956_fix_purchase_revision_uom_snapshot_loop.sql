-- Keep the purchase-line JSON payload distinct from the reversal journal JSON.
-- This preserves selected UoM snapshots when a purchase invoice is revised.
BEGIN;

DO $patch$
DECLARE
  v_definition text;
  v_patched text;
  v_start integer;
  v_end integer;
  v_marker_pos integer;
  v_loop_pos integer;
  v_loop text;
BEGIN
  SELECT pg_get_functiondef(
    'public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)'::regprocedure
  ) INTO v_definition;

  IF v_definition IS NULL THEN
    RAISE EXCEPTION 'Purchase invoice update RPC was not found';
  END IF;

  IF position('v_line_item' IN v_definition) > 0 THEN
    RETURN;
  END IF;

  -- Locate the persistence loop after the old purchase lines are removed.
  v_marker_pos := strpos(
    v_definition,
    'DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;'
  );
  IF v_marker_pos = 0 THEN
    RAISE EXCEPTION 'Could not locate the purchase revision line replacement';
  END IF;
  v_loop_pos := strpos(
    substr(
      v_definition,
      v_marker_pos + length('DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;')
    ),
    'FOR v_item IN SELECT value FROM jsonb_array_elements(p_payload->''items'') LOOP'
  );
  IF v_loop_pos = 0 THEN
    RAISE EXCEPTION 'Could not locate the purchase revision item persistence loop';
  END IF;
  v_start := v_marker_pos
    + length('DELETE FROM public.purchase_items WHERE purchase_id=v_purchase_id;')
    + v_loop_pos - 1;

  v_end := strpos(substr(v_definition, v_start), 'END LOOP;');
  IF v_end = 0 THEN
    RAISE EXCEPTION 'Could not locate the end of the purchase revision item loop';
  END IF;
  v_end := v_start + v_end - 1;
  v_end := v_end + length('END LOOP;') - 1;

  v_loop := substr(v_definition, v_start, v_end - v_start + 1);
  -- Rename only the standalone JSON variable. Do not alter identifiers such
  -- as v_item_discount_percent or any other variable with the same prefix.
  v_loop := regexp_replace(
    v_loop,
    '(^|[^[:alnum:]_])v_item([^[:alnum:]_]|$)',
    E'\\1v_line_item\\2',
    'g'
  );

  -- Validate the actual token boundaries rather than requiring a particular
  -- punctuation shape at the resolver call site.
  IF position('FOR v_line_item IN' IN v_loop) = 0
     OR position('v_line_item->>' IN v_loop) = 0
     OR regexp_like(v_loop, '(^|[^[:alnum:]_])v_item([^[:alnum:]_]|$)') THEN
    RAISE EXCEPTION 'Could not safely rename the purchase revision line JSON variable';
  END IF;

  v_patched := overlay(
    v_definition PLACING v_loop FROM v_start FOR (v_end - v_start + 1)
  );
  IF position('v_line_item jsonb;' IN v_patched) = 0 THEN
    v_patched := replace(
      v_patched,
      '  v_item jsonb;' || chr(10),
      '  v_item jsonb;' || chr(10) || '  v_line_item jsonb;' || chr(10)
    );
  END IF;

  IF v_patched = v_definition OR position('v_line_item jsonb;' IN v_patched) = 0 THEN
    RAISE EXCEPTION 'Could not safely isolate purchase revision line payload';
  END IF;

  EXECUTE v_patched;
END;
$patch$;

COMMIT;
