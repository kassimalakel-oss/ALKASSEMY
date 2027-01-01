begin;
create or replace function integration_private.api_list_company_webhook_endpoints(p_company_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid();v_result jsonb;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 if not private.has_company_permission(p_company_id,'integrations','view') then raise exception 'permission_denied' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',e.id,'company_id',e.company_id,'integration_id',e.integration_id,'name',e.name,
  'direction',e.direction,'endpoint_url',e.endpoint_url,'is_enabled',e.is_enabled,
  'verification_status',e.verification_status,'subscribed_events',e.subscribed_events,
  'replay_window_seconds',e.replay_window_seconds,'created_at',e.created_at,'updated_at',e.updated_at
 ) order by e.created_at desc),'[]'::jsonb)
 into v_result from integration_private.webhook_endpoints e where e.company_id=p_company_id;
 return v_result;
end $$;

create or replace function public.integration_list_company_webhook_endpoints(p_company_id uuid)
returns jsonb language sql security invoker set search_path=''
as $$ select integration_private.api_list_company_webhook_endpoints($1) $$;
grant execute on function integration_private.api_list_company_webhook_endpoints(uuid) to authenticated;
revoke all on function public.integration_list_company_webhook_endpoints(uuid) from public,anon;
grant execute on function public.integration_list_company_webhook_endpoints(uuid) to authenticated;
commit;