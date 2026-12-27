
do $$
declare d text; old_text text; new_text text;
begin
 select pg_get_functiondef('public.integration_import_voucher_document(uuid)'::regprocedure) into d;
 old_text:=E' v_rate numeric; v_amount numeric; v_method text; v_payload jsonb; v_result jsonb;';
 new_text:=E' v_rate numeric; v_amount numeric; v_method text; v_payload jsonb; v_result jsonb; v_period_id uuid;';
 if position(old_text in d)=0 then raise exception 'voucher_period_variable_patch_not_found'; end if;
 d:=replace(d,old_text,new_text);
 old_text:=E' v_date:=coalesce(nullif(v_data->>''date'','''')::date,current_date);\n v_amount:=';
 new_text:=E' v_date:=coalesce(nullif(v_data->>''date'','''')::date,current_date);\n v_period_id:=cfg.default_period_id;\n if v_period_id is null or not exists(select 1 from public.fiscal_periods fp where fp.id=v_period_id\n  and fp.company_id=d.company_id and fp.is_active and not fp.is_closed and v_date between fp.start_date and fp.end_date) then\n  select fp.id into v_period_id from public.fiscal_periods fp where fp.company_id=d.company_id\n   and fp.is_active and not fp.is_closed and v_date between fp.start_date and fp.end_date\n   order by fp.start_date desc limit 1;\n end if;\n if v_period_id is null then raise exception ''open_fiscal_period_required_for_voucher_import''; end if;\n v_amount:=';
 if position(old_text in d)=0 then raise exception 'voucher_period_resolution_anchor_not_found'; end if;
 d:=replace(d,old_text,new_text);
 old_text:=E'''period_id'',cfg.default_period_id,''cash_box_id''';
 new_text:=E'''period_id'',v_period_id,''cash_box_id''';
 if position(old_text in d)=0 then raise exception 'voucher_period_payload_patch_not_found'; end if;
 d:=replace(d,old_text,new_text);
 execute d;
end $$;
