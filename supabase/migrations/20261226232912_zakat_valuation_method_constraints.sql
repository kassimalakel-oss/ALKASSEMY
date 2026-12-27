-- Prevent selecting inventory valuation methods that the live-source engine does not yet execute.
alter table zakat_private.source_classifications
 add constraint source_classifications_valuation_method_supported
 check (
  (source_type='ledger_account' and valuation_method='ledger_balance')
  or
  (source_type='inventory_category' and valuation_method='moving_average')
 );
