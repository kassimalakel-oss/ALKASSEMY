do $$
declare v_def text;
begin
 select pg_get_functiondef('integration_private.trg_enqueue_erp_master_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'begin\n  v_company :=',
  E'begin\n  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n  v_company :=');
 execute v_def;

 select pg_get_functiondef('integration_private.trg_enqueue_erp_document_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'begin\n  r := to_jsonb(new);',
  E'begin\n  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n  r := to_jsonb(new);');
 execute v_def;

 select pg_get_functiondef('integration_private.trg_enqueue_stock_movement_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'begin\n  if new.company_id is null then return new; end if;',
  E'begin\n  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n  if new.company_id is null then return new; end if;');
 execute v_def;

 select pg_get_functiondef('public.integration_worker_apply_master_event(uuid,uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'begin\n if coalesce(auth.role(),'''')',
  E'begin\n perform set_config(''app.integration_inbound'',''true'',true);\n if coalesce(auth.role(),'''')');
 execute v_def;

 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E' v_result:=public.sync_purchase_invoice_create_v1(p_document_id,v_payload);',
  E' perform set_config(''app.integration_inbound'',''true'',true);\n v_result:=public.sync_purchase_invoice_create_v1(p_document_id,v_payload);');
 execute v_def;
end $$;
