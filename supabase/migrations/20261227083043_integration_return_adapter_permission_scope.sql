do $$
declare d text; old_text text; new_text text;
begin
 select pg_get_functiondef('public.integration_import_return_document(uuid)'::regprocedure) into d;
 old_text:=E'if not private.has_company_permission(d.company_id,case when d.document_kind=''sales_return'' then ''sales'' else ''purchases'' end,''create'') then';
 new_text:=E'if not private.has_company_permission(d.company_id,case when d.document_kind=''sales_return'' then ''sales_returns'' else ''purchase_returns'' end,''create'') then';
 if position(old_text in d)=0 then raise exception 'return_permission_module_patch_not_found'; end if;
 d:=replace(d,old_text,new_text);
 execute d;
end $$;