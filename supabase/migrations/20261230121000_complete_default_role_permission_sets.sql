-- Re-run the idempotent company-wide provisioner to merge canonical permission
-- sets into pre-existing default roles without removing any custom permissions.
do $$
declare v_company_id uuid;
begin
  for v_company_id in select id from public.companies order by created_at,id loop
    perform private.ensure_company_default_roles_v1(v_company_id);
  end loop;
end $$;
