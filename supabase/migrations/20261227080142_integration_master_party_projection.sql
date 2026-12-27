create or replace function public.integration_worker_apply_master_event(p_job_id uuid,p_lock_token uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 j integration_private.inbound_event_jobs%rowtype;
 i integration_private.company_integrations%rowtype;
 e integration_private.events%rowtype;
 d jsonb; ext text; v_code text; v_name text; v_local uuid; v_party uuid;
 v_entity text; v_active boolean;
begin
 if coalesce(auth.role(),'') not in ('service_role','supabase_admin') then raise exception 'worker_only'; end if;
 select * into j from integration_private.inbound_event_jobs
 where id=p_job_id and status='processing' and lock_token=p_lock_token for update;
 if not found then raise exception 'job_lock_invalid'; end if;
 select * into i from integration_private.company_integrations
 where id=j.integration_id and company_id=j.company_id and is_enabled=true
 and status in ('connected','configured','degraded');
 if not found then raise exception 'integration_not_enabled_or_company_mismatch'; end if;
 select * into e from integration_private.events
 where id=j.event_id and company_id=j.company_id and integration_id=j.integration_id;
 if not found or e.source<>'webhook' then raise exception 'inbound_event_not_found'; end if;
 d:=coalesce(e.payload->'data',e.payload->'object',e.payload);
 if jsonb_typeof(d)<>'object' then raise exception 'normalized_object_required'; end if;
 v_entity:=case
  when j.event_type in ('customer.created','customer.updated','crm.customer.created','crm.customer.updated','customer.upsert') then 'customer'
  when j.event_type in ('supplier.created','supplier.updated','crm.supplier.created','crm.supplier.updated','supplier.upsert') then 'supplier'
  when j.event_type in ('product.created','product.updated','catalog.product.created','catalog.product.updated','product.upsert') then 'product'
  else null end;
 if v_entity is null then return jsonb_build_object('supported',false,'reason','event_type_not_supported_by_master_adapter'); end if;
 ext:=coalesce(nullif(d->>'external_id',''),nullif(d->>'id',''),nullif(d->>'reference',''));
 v_code:=nullif(btrim(coalesce(d->>'code',d->>'sku','')),'');
 v_name:=nullif(btrim(coalesce(d->>'name',d->>'display_name','')),'');
 if ext is null or length(ext)>200 then raise exception 'external_id_required_or_invalid'; end if;
 if v_code is null or length(v_code)>100 then raise exception 'entity_code_required_or_invalid'; end if;
 if v_name is null or length(v_name)>300 then raise exception 'entity_name_required_or_invalid'; end if;
 v_active:=case when d ? 'is_active' then coalesce((d->>'is_active')::boolean,true) else true end;
 perform pg_advisory_xact_lock(hashtextextended('integration-master:'||j.company_id::text||':'||v_entity||':'||ext,0));
 select local_id into v_local from integration_private.external_object_links
 where integration_id=i.id and entity_type=v_entity and external_id=ext;
 if v_entity='customer' then
  if v_local is null then select id into v_local from public.customers where company_id=j.company_id and code=v_code; end if;
  if v_local is null then
   insert into public.customers(company_id,code,name,phone,email,address,tax_number,is_active)
   values(j.company_id,v_code,v_name,nullif(d->>'phone',''),nullif(d->>'email',''),nullif(d->>'address',''),nullif(d->>'tax_number',''),v_active) returning id into v_local;
  else
   update public.customers set code=v_code,name=v_name,phone=coalesce(nullif(d->>'phone',''),phone),
    email=coalesce(nullif(d->>'email',''),email),address=coalesce(nullif(d->>'address',''),address),
    tax_number=coalesce(nullif(d->>'tax_number',''),tax_number),is_active=v_active,updated_at=now()
   where id=v_local and company_id=j.company_id;
   if not found then raise exception 'linked_customer_company_mismatch'; end if;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('integration-party:'||j.company_id::text||':customer:'||v_local::text,0));
  select id into v_party from public.parties where company_id=j.company_id and customer_id=v_local limit 1;
  if v_party is null then
   insert into public.parties(company_id,party_type,roles,code,first_name,full_name,email,phone,address,tax_number,customer_id,is_active)
   select j.company_id,'customer',array['customer']::text[],c.code,c.name,c.name,c.email,c.phone,c.address,c.tax_number,c.id,c.is_active
   from public.customers c where c.id=v_local and c.company_id=j.company_id
   returning id into v_party;
  else
   update public.parties p set code=c.code,first_name=c.name,full_name=c.name,email=c.email,phone=c.phone,
    address=c.address,tax_number=c.tax_number,is_active=c.is_active,updated_at=now()
   from public.customers c where p.id=v_party and c.id=v_local and c.company_id=j.company_id;
  end if;
 elsif v_entity='supplier' then
  if v_local is null then select id into v_local from public.suppliers where company_id=j.company_id and code=v_code; end if;
  if v_local is null then
   insert into public.suppliers(company_id,code,name,phone,email,address,tax_number,is_active)
   values(j.company_id,v_code,v_name,nullif(d->>'phone',''),nullif(d->>'email',''),nullif(d->>'address',''),nullif(d->>'tax_number',''),v_active) returning id into v_local;
  else
   update public.suppliers set code=v_code,name=v_name,phone=coalesce(nullif(d->>'phone',''),phone),
    email=coalesce(nullif(d->>'email',''),email),address=coalesce(nullif(d->>'address',''),address),
    tax_number=coalesce(nullif(d->>'tax_number',''),tax_number),is_active=v_active,updated_at=now()
   where id=v_local and company_id=j.company_id;
   if not found then raise exception 'linked_supplier_company_mismatch'; end if;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('integration-party:'||j.company_id::text||':supplier:'||v_local::text,0));
  select id into v_party from public.parties where company_id=j.company_id and supplier_id=v_local limit 1;
  if v_party is null then
   insert into public.parties(company_id,party_type,roles,code,first_name,full_name,email,phone,address,tax_number,supplier_id,is_active)
   select j.company_id,'supplier',array['supplier']::text[],s.code,s.name,s.name,s.email,s.phone,s.address,s.tax_number,s.id,s.is_active
   from public.suppliers s where s.id=v_local and s.company_id=j.company_id
   returning id into v_party;
  else
   update public.parties p set code=s.code,first_name=s.name,full_name=s.name,email=s.email,phone=s.phone,
    address=s.address,tax_number=s.tax_number,is_active=s.is_active,updated_at=now()
   from public.suppliers s where p.id=v_party and s.id=v_local and s.company_id=j.company_id;
  end if;
 else
  if v_local is null then select id into v_local from public.products where company_id=j.company_id and code=v_code; end if;
  if v_local is null then
   insert into public.products(company_id,code,name,name_ar,barcode,unit,category,brand,is_active)
   values(j.company_id,v_code,v_name,nullif(d->>'name_ar',''),nullif(d->>'barcode',''),
    coalesce(nullif(d->>'unit',''),'piece'),nullif(d->>'category',''),nullif(d->>'brand',''),v_active)
   returning id into v_local;
  else
   update public.products set code=v_code,name=v_name,name_ar=coalesce(nullif(d->>'name_ar',''),name_ar),
    barcode=coalesce(nullif(d->>'barcode',''),barcode),unit=coalesce(nullif(d->>'unit',''),unit),
    category=coalesce(nullif(d->>'category',''),category),brand=coalesce(nullif(d->>'brand',''),brand),
    is_active=v_active,updated_at=now()
   where id=v_local and company_id=j.company_id;
   if not found then raise exception 'linked_product_company_mismatch'; end if;
  end if;
 end if;
 insert into integration_private.external_object_links(company_id,integration_id,entity_type,external_id,local_id)
 values(j.company_id,i.id,v_entity,ext,v_local)
 on conflict(integration_id,entity_type,external_id) do update
 set local_id=excluded.local_id,updated_at=now()
 where integration_private.external_object_links.company_id=excluded.company_id;
 return jsonb_build_object('supported',true,'entity_type',v_entity,'local_id',v_local,
  'party_id',v_party,'external_id',ext);
end;
$$;
revoke all on function public.integration_worker_apply_master_event(uuid,uuid) from public,anon,authenticated;
grant execute on function public.integration_worker_apply_master_event(uuid,uuid) to service_role;
