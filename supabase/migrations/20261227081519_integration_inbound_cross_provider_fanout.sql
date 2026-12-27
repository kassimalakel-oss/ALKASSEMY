do $$
declare v_def text;
begin
 select pg_get_functiondef('integration_private.trg_enqueue_erp_master_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,E'  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n','');
 execute v_def;

 select pg_get_functiondef('integration_private.trg_enqueue_erp_document_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,E'  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n','');
 execute v_def;

 select pg_get_functiondef('integration_private.trg_enqueue_stock_movement_event()'::regprocedure) into v_def;
 v_def:=replace(v_def,E'  if current_setting(''app.integration_inbound'',true) = ''true'' then return new; end if;\n','');
 execute v_def;

 select pg_get_functiondef('integration_private.enqueue_erp_event_internal(uuid,text,text,jsonb)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'  v_added integer := 0;\nbegin',
  E'  v_added integer := 0;\n  v_source_integration_id uuid := nullif(current_setting(''app.integration_source_integration_id'',true),'''')::uuid;\nbegin');
 v_def:=replace(v_def,
  E'      and e.secret_ref_id is not null\n      and (p_event_type = any(e.subscribed_events) or ''*'' = any(e.subscribed_events))',
  E'      and e.secret_ref_id is not null\n      and (v_source_integration_id is null or e.integration_id is distinct from v_source_integration_id)\n      and (p_event_type = any(e.subscribed_events) or ''*'' = any(e.subscribed_events))');
 execute v_def;

 select pg_get_functiondef('public.integration_worker_apply_master_event(uuid,uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E' perform set_config(''app.integration_inbound'',''true'',true);\n',
  '');
 v_def:=replace(v_def,
  E' select * into e from integration_private.events',
  E' perform set_config(''app.integration_source_integration_id'',i.id::text,true);\n select * into e from integration_private.events');
 execute v_def;

 select pg_get_functiondef('public.integration_import_financial_document(uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E' perform set_config(''app.integration_inbound'',''true'',true);',
  E' perform set_config(''app.integration_source_integration_id'',d.integration_id::text,true);');
 execute v_def;
end $$;