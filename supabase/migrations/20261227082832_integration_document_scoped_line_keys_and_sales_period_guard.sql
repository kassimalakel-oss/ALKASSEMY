
do $$
declare v_def text; v_old text; v_new text;
begin
 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_old:=E'''external_line_id'',nullif(v_item->>''external_line_id'','''')';
 v_new:=E'''external_line_id'',d.external_document_id||'':''||nullif(v_item->>''external_line_id'','''')';
 if position(v_old in v_def)=0 then raise exception 'purchase_line_external_key_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;

 select pg_get_functiondef('public.integration_import_sales_invoice(uuid)'::regprocedure) into v_def;
 v_old:=E' v_date date; v_due date; v_currency text; v_base text; v_rate numeric; v_paid numeric:=0;';
 v_new:=E' v_date date; v_due date; v_currency text; v_base text; v_rate numeric; v_paid numeric:=0;\n v_period_id uuid; v_header_tax_rate numeric:=0;';
 if position(v_old in v_def)=0 then raise exception 'sales_period_variable_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E' v_due:=nullif(v_data->>''due_date'','''')::date;\n select coalesce(nullif(cs.base_currency_code,'''')';
 v_new:=E' v_due:=nullif(v_data->>''due_date'','''')::date;\n v_header_tax_rate:=coalesce(nullif(v_data->>''tax_rate'','''')::numeric,0);\n v_period_id:=cfg.default_period_id;\n if v_period_id is null then\n  select fp.id into v_period_id from public.fiscal_periods fp\n  where fp.company_id=d.company_id and fp.is_active and not fp.is_closed\n   and current_date between fp.start_date and fp.end_date order by fp.start_date desc limit 1;\n end if;\n if v_period_id is null or not exists(select 1 from public.fiscal_periods fp where fp.id=v_period_id\n   and fp.company_id=d.company_id and fp.is_active and not fp.is_closed\n   and current_date between fp.start_date and fp.end_date) then raise exception ''open_fiscal_period_required_for_sales_import''; end if;\n select coalesce(nullif(cs.base_currency_code,'''')';
 if position(v_old in v_def)=0 then raise exception 'sales_period_resolution_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E'  v_tax_rate:=coalesce(nullif(v_item->>''tax_rate'','''')::numeric,v_tax_rate);\n  if v_tax_rate<=0 then v_tax_rate:=coalesce(nullif(v_data->>''tax_rate'','''')::numeric,0); end if;';
 v_new:=E'  v_tax_rate:=coalesce(nullif(v_item->>''tax_rate'','''')::numeric,v_header_tax_rate);\n  if v_tax_rate<=0 then v_tax_rate:=v_header_tax_rate; end if;';
 if position(v_old in v_def)=0 then raise exception 'sales_line_tax_fallback_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E'''product_id'',v_product_id,''product_name'',v_product_name,''external_line_id'',v_line_ext,';
 v_new:=E'''product_id'',v_product_id,''product_name'',v_product_name,''external_line_id'',d.external_document_id||'':''||v_line_ext,';
 if position(v_old in v_def)=0 then raise exception 'sales_line_external_key_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new);
 v_old:=E'''party_id'',v_party_id,''period_id'',cfg.default_period_id,''cash_box_id'',cfg.default_cash_box_id,';
 v_new:=E'''party_id'',v_party_id,''period_id'',v_period_id,''cash_box_id'',cfg.default_cash_box_id,';
 if position(v_old in v_def)=0 then raise exception 'sales_period_payload_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;

 select pg_get_functiondef('public.integration_import_return_document(uuid)'::regprocedure) into v_def;
 v_old:=E'  v_line_ext:=nullif(v_item->>''external_line_id'','''');';
 v_new:=E'  v_line_ext:=v_source_ext||'':''||nullif(v_item->>''external_line_id'','''');';
 if position(v_old in v_def)=0 then raise exception 'return_line_external_key_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;

 select pg_get_functiondef('public.integration_import_voucher_document(uuid)'::regprocedure) into v_def;
 v_old:=E' v_data:=coalesce(d.payload->''data'',d.payload->''object'',d.payload);\n v_party_entity:=';
 v_new:=E' v_data:=coalesce(d.payload->''data'',d.payload->''object'',d.payload);\n if nullif(d.external_document_id,'''') is null then raise exception ''voucher_external_document_id_required''; end if;\n v_party_entity:=';
 if position(v_old in v_def)=0 then raise exception 'voucher_external_id_patch_not_found'; end if;
 v_def:=replace(v_def,v_old,v_new); execute v_def;
end $$;
