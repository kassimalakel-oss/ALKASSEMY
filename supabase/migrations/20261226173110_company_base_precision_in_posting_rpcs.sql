-- Remove legacy YER assumptions from posting/cancellation paths and round
-- every converted amount using the configured company/currency precision.
DO $$
DECLARE
  v_signature text;
  v_oid regprocedure;
  v_definition text;
  v_original text;
  v_guard text := E'IF v_base_currency IS NULL OR btrim(v_base_currency) = '''' THEN\n    RAISE EXCEPTION USING ERRCODE=''22023'', MESSAGE=''Company base currency is not configured'';\n  END IF;';
  v_signatures text[] := ARRAY[
    'public.cancel_pos_return_v1(uuid,text)',
    'public.cancel_pos_transaction_v1(uuid,text)',
    'public.cancel_purchase_invoice_v1(uuid,text)',
    'public.cancel_return_v1(text,uuid,text)',
    'public.cancel_sales_invoice_v1(uuid,text)',
    'public.cancel_voucher_v1(text,uuid,text)',
    'public.close_pos_session_v1(uuid,numeric,uuid,text)',
    'public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)',
    'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)',
    'public.guard_sales_return_source_line()',
    'public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)',
    'public.sync_purchase_invoice_create_v1(uuid,jsonb)',
    'public.sync_purchase_invoice_update_internal_v1(uuid,jsonb)',
    'public.sync_sales_invoice_create_v1(uuid,jsonb)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_signatures LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Required currency posting function not found: %', v_signature;
    END IF;
    v_definition := pg_get_functiondef(v_oid);
    v_original := v_definition;
    v_definition := replace(
      v_definition,
      'v_base_currency:=COALESCE(v_base_currency,''YER'');',
      v_guard
    );
    v_definition := replace(
      v_definition,
      'v_base_currency := COALESCE(v_base_currency,''YER'');',
      v_guard
    );
    v_definition := replace(
      v_definition,
      'v_base_currency := COALESCE(v_base_currency, ''YER'');',
      v_guard
    );
    IF v_signature = 'public.guard_sales_return_source_line()' THEN
      v_definition := replace(
        v_definition,
        'COALESCE(v_base_currency, ''YER'')',
        'v_base_currency'
      );
      v_definition := replace(
        v_definition,
        '  IF v_cost IS NULL OR v_cost < 0',
        v_guard || E'\n  IF v_cost IS NULL OR v_cost < 0'
      );
    END IF;
    IF v_definition = v_original THEN
      RAISE EXCEPTION 'Expected legacy base-currency fallback was not found in %', v_signature;
    END IF;
    EXECUTE v_definition;
  END LOOP;
END;
$$;

DO $$
DECLARE
  v_signature text;
  v_oid regprocedure;
  v_definition text;
  v_original text;
  v_signatures text[] := ARRAY[
    'public.cancel_voucher_v1(text,uuid,text)',
    'public.close_pos_session_v1(uuid,numeric,uuid,text)',
    'public.create_pos_return_full_v1(uuid,uuid,uuid,uuid,uuid,uuid,text,jsonb,text,uuid,text,numeric,uuid)',
    'public.create_pos_transaction_full_v2(uuid,uuid,uuid,uuid,uuid,text,jsonb,text,numeric,numeric,uuid,text,uuid,text,numeric,uuid)',
    'public.post_voucher_header_core_v1(text,uuid,uuid,uuid,uuid)',
    'public.sync_invoice_payment_create_v1(uuid,jsonb)',
    'public.sync_purchase_invoice_create_v1(uuid,jsonb)',
    'public.sync_return_create_core_v1(uuid,jsonb,text)',
    'public.sync_sales_invoice_create_v1(uuid,jsonb)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_signatures LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN RAISE EXCEPTION 'Required posting function not found: %', v_signature; END IF;
    v_definition := pg_get_functiondef(v_oid);
    v_original := v_definition;

    -- Voucher posting and cancellation.
    v_definition := replace(v_definition, 'round(v_amount/v_rate,2)',
      'public.round_currency_amount(v_amount/v_rate,v_base_currency)');

    -- POS session cash variance: round first in cash currency, then in base currency.
    v_definition := replace(v_definition, 'round(p_actual_cash-v_expected,2)',
      'public.round_currency_amount(p_actual_cash-v_expected,v_cash_currency)');
    v_definition := replace(v_definition, 'round(abs(v_difference)/v_rate,2)',
      'public.round_currency_amount(abs(v_difference)/v_rate,v_base_currency)');

    -- POS return base-currency totals.
    v_definition := replace(v_definition, 'round(v_total/p_exchange_rate,2)',
      'public.round_currency_amount(v_total/p_exchange_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_tax/p_exchange_rate,2)',
      'public.round_currency_amount(v_tax/p_exchange_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_discount/p_exchange_rate,2)',
      'public.round_currency_amount(v_discount/p_exchange_rate,v_base_currency)');

    -- POS sale base-currency fallback snapshots.
    v_definition := replace(v_definition,
      'round(COALESCE(v_txn.total_amount,0)/p_exchange_rate,2)',
      'public.round_currency_amount(COALESCE(v_txn.total_amount,0)/p_exchange_rate,v_base_currency)');
    v_definition := replace(v_definition,
      'round(COALESCE(v_txn.tax_amount,0)/p_exchange_rate,2)',
      'public.round_currency_amount(COALESCE(v_txn.tax_amount,0)/p_exchange_rate,v_base_currency)');
    v_definition := replace(v_definition,
      'round(COALESCE(v_txn.discount_amount,0)/p_exchange_rate,2)',
      'public.round_currency_amount(COALESCE(v_txn.discount_amount,0)/p_exchange_rate,v_base_currency)');

    -- Invoice payment balance is stored in the invoice's original currency.
    v_definition := replace(v_definition, 'round(v_paid+v_amount,2)',
      'public.round_currency_amount(v_paid+v_amount,COALESCE(v_invoice_currency,v_currency))');
    v_definition := replace(v_definition, 'round(GREATEST(v_total-v_paid,0),2)',
      'public.round_currency_amount(GREATEST(v_total-v_paid,0),COALESCE(v_invoice_currency,v_currency))');
    v_definition := replace(v_definition, 'v_remaining<=0.009', 'v_remaining<=0');

    -- Purchase invoice base-currency snapshots and original-currency line total.
    v_definition := replace(v_definition, 'round(v_total / v_rate, 2)',
      'public.round_currency_amount(v_total / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_subtotal / v_rate, 2)',
      'public.round_currency_amount(v_subtotal / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_discount / v_rate, 2)',
      'public.round_currency_amount(v_discount / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_bonus / v_rate, 2)',
      'public.round_currency_amount(v_bonus / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_tax / v_rate, 2)',
      'public.round_currency_amount(v_tax / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_paid / v_rate, 2)',
      'public.round_currency_amount(v_paid / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_remaining / v_rate, 2)',
      'public.round_currency_amount(v_remaining / v_rate,v_base_currency)');
    v_definition := replace(v_definition,
      'round((v_quantity*v_unit_price-v_item_discount-v_item_header_discount-v_item_bonus),2)',
      'public.round_currency_amount((v_quantity*v_unit_price-v_item_discount-v_item_header_discount-v_item_bonus),v_currency)');

    -- Return inventory cost and base-currency journal amounts.
    v_definition := replace(v_definition,
      'round(v_inventory_cost + (v_quantity * v_cost), 2)',
      'public.round_currency_amount(v_inventory_cost + (v_quantity * v_cost),v_base_currency)');
    v_definition := replace(v_definition, 'round(v_total/v_rate,2)',
      'public.round_currency_amount(v_total/v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_tax/v_rate,2)',
      'public.round_currency_amount(v_tax/v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_total_base-v_tax_base-v_inventory_cost,2)',
      'public.round_currency_amount(v_total_base-v_tax_base-v_inventory_cost,v_base_currency)');

    -- Sales invoice cost and remaining base amount.
    v_definition := replace(v_definition, 'round(v_total_cost, 2)',
      'public.round_currency_amount(v_total_cost,v_base_currency)');
    v_definition := replace(v_definition, 'round(v_remaining / v_rate, 2)',
      'public.round_currency_amount(v_remaining / v_rate,v_base_currency)');
    v_definition := replace(v_definition, 'v_base_total := v_total / v_rate;',
      'v_base_total := public.round_currency_amount(v_total / v_rate,v_base_currency);');
    v_definition := replace(v_definition, 'v_base_discount := v_discount / v_rate;',
      'v_base_discount := public.round_currency_amount(v_discount / v_rate,v_base_currency);');
    v_definition := replace(v_definition, 'v_base_bonus := v_bonus / v_rate;',
      'v_base_bonus := public.round_currency_amount(v_bonus / v_rate,v_base_currency);');
    v_definition := replace(v_definition, 'v_base_tax := v_tax / v_rate;',
      'v_base_tax := public.round_currency_amount(v_tax / v_rate,v_base_currency);');
    v_definition := replace(v_definition, 'v_base_paid := v_paid / v_rate;',
      'v_base_paid := public.round_currency_amount(v_paid / v_rate,v_base_currency);');
    v_definition := replace(v_definition,
      'v_base_net_sales := v_base_total - v_base_tax + v_base_discount + v_base_bonus;',
      'v_base_net_sales := public.round_currency_amount(v_base_total - v_base_tax + v_base_discount + v_base_bonus,v_base_currency);');

    IF v_definition <> v_original THEN
      EXECUTE v_definition;
    END IF;
  END LOOP;
END;
$$;
