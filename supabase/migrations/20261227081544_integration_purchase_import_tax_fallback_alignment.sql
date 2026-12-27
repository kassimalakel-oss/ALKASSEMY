do $$
declare v_def text;
begin
 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'  v_item_tax_rate:=coalesce(nullif(v_item->>''tax_rate'','''')::numeric,v_tax_rate);',
  E'  v_item_tax_rate:=coalesce(nullif(v_item->>''tax_rate'','''')::numeric,v_tax_rate);\n  if v_item_tax_rate<=0 then v_item_tax_rate:=v_tax_rate; end if;');
 execute v_def;
end $$;