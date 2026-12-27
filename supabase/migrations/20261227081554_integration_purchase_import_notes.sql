do $$
declare v_def text;
begin
 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'  ''bonus_amount'',v_bonus,''tax_rate'',v_tax_rate,''requested_status'',''confirmed'',',
  E'  ''bonus_amount'',v_bonus,''tax_rate'',v_tax_rate,''notes'',nullif(v_data->>''notes'',''''),''requested_status'',''confirmed'',');
 execute v_def;
end $$;