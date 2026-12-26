DO $verify$
DECLARE v_fixture record; v_version integer; v_stock numeric; v_updates integer; v_active_lines integer; v_archived_lines integer;
BEGIN
  SELECT * INTO v_fixture FROM public.sales_revision_concurrency_fixture LIMIT 1;
  SELECT document_version INTO v_version FROM public.sales_invoices WHERE id=v_fixture.invoice_id;
  SELECT quantity INTO v_stock FROM public.product_stock
   WHERE company_id='c2222222-2222-4222-8222-222222222222'
     AND product_id='c8888888-8888-4888-8888-888888888888'
     AND warehouse_id='c5555555-5555-4555-8555-555555555555';
  SELECT count(*) INTO v_updates FROM public.offline_operation_inbox
   WHERE company_id='c2222222-2222-4222-8222-222222222222'
     AND operation_type='sales_invoice.update' AND status='completed';
  SELECT count(*) INTO v_active_lines FROM public.sales_invoice_items WHERE invoice_id=v_fixture.invoice_id;
  SELECT count(*) INTO v_archived_lines FROM public.financial_document_revision_lines
   WHERE document_type='sales_invoice' AND document_id=v_fixture.invoice_id;
  IF v_version<>v_fixture.expected_version+2 OR v_stock<>8 OR v_updates<>1
     OR v_active_lines<>1 OR v_archived_lines<>1
     OR NOT EXISTS (SELECT 1 FROM public.sales_invoices WHERE id=v_fixture.invoice_id
       AND status='confirmed' AND is_posted=true AND total_amount=820)
     OR (SELECT count(*) FROM public.stock_movements
          WHERE reference_id=v_fixture.invoice_id AND reference_type='sale' AND type='sale_out')<>2
     OR (SELECT count(*) FROM public.stock_movements
          WHERE reference_id=v_fixture.invoice_id AND reference_type='sale_cancellation' AND type='reversal_in')<>1 THEN
    RAISE EXCEPTION 'Concurrent sales revision did not serialize to exactly one successful revision (version %, stock %, updates %, lines %, archived %)',
      v_version,v_stock,v_updates,v_active_lines,v_archived_lines;
  END IF;
END;
$verify$;
