do $$
declare v_def text;
begin
 select pg_get_functiondef('public.integration_worker_apply_master_event(uuid,uuid)'::regprocedure) into v_def;
 v_def:=replace(v_def,
  E'  if v_local is null then select id into v_local from public.customers where company_id=j.company_id and code=v_code; end if;',
  E'  if v_local is null then\n   select id into v_local from public.customers where company_id=j.company_id and code=v_code;\n   if v_local is not null then raise exception ''customer_code_collision_requires_explicit_link''; end if;\n  end if;');
 v_def:=replace(v_def,
  E'  if v_local is null then select id into v_local from public.suppliers where company_id=j.company_id and code=v_code; end if;',
  E'  if v_local is null then\n   select id into v_local from public.suppliers where company_id=j.company_id and code=v_code;\n   if v_local is not null then raise exception ''supplier_code_collision_requires_explicit_link''; end if;\n  end if;');
 v_def:=replace(v_def,
  E'  if v_local is null then select id into v_local from public.products where company_id=j.company_id and code=v_code; end if;',
  E'  if v_local is null then\n   select id into v_local from public.products where company_id=j.company_id and code=v_code;\n   if v_local is not null then raise exception ''product_code_collision_requires_explicit_link''; end if;\n  end if;');
 execute v_def;
end $$;