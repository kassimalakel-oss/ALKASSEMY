-- End-to-end inbound purchase invoice import through the existing atomic purchase sync.
-- Uses a real active company fixture but rolls back every inserted row and ledger effect.
begin;

do $$
declare
 candidate record;
 v_company uuid; v_actor uuid; v_branch uuid; v_warehouse uuid; v_period uuid;
 v_integration uuid; v_supplier uuid; v_party uuid; v_product uuid; v_event uuid;
 v_customer uuid; v_customer_party uuid; v_sales_doc uuid; v_sales_return_doc uuid;
 v_purchase_return_doc uuid; v_receipt_doc uuid; v_payment_doc uuid; v_bad_return_doc uuid;
 v_failed boolean:=false;
 v_job record; v_doc uuid; v_result jsonb;
 v_supplier_external text:='test-supplier-'||gen_random_uuid()::text;
 v_product_external text:='test-product-'||gen_random_uuid()::text;
 v_document_external text:='test-purchase-'||gen_random_uuid()::text;
 v_customer_external text:='test-customer-'||gen_random_uuid()::text;
 v_sales_external text:='test-sales-'||gen_random_uuid()::text;
begin
 for candidate in
  select up.id actor_id,up.company_id,b.id branch_id,w.id warehouse_id,fp.id period_id
  from public.user_profiles up
  join public.companies c on c.id=up.company_id and c.is_active
  join public.company_branches b on b.company_id=c.id and b.is_active
  join public.warehouses w on w.company_id=c.id and w.is_active and (w.branch_id is null or w.branch_id=b.id)
  join public.fiscal_periods fp on fp.company_id=c.id and fp.is_active and not fp.is_closed
   and current_date between fp.start_date and fp.end_date
  where up.is_active and up.company_id is not null
   and (lower(coalesce(up.role,'')) in ('admin','owner') or lower(coalesce(up.user_type,'')) in ('admin','owner'))
   and exists(select 1 from public.company_settings cs where cs.company_id=c.id and nullif(cs.base_currency_code,'') is not null)
   and (select count(*) from public.chart_of_accounts a where a.company_id=c.id and a.is_active and a.is_postable and a.code in ('1200','2100','1300','4000','5000','4010','1110'))=7
  order by up.created_at desc
 loop
  perform set_config('request.jwt.claim.sub',candidate.actor_id::text,true);
  perform set_config('request.jwt.claim.role','authenticated',true);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',candidate.actor_id,'role','authenticated')::text,true);
  if private.has_company_permission(candidate.company_id,'purchases','create')
    and private.has_company_permission(candidate.company_id,'sales','create')
    and private.has_company_permission(candidate.company_id,'sales_returns','create')
    and private.has_company_permission(candidate.company_id,'purchase_returns','create')
    and private.has_company_permission(candidate.company_id,'receipt_vouchers','create')
    and private.has_company_permission(candidate.company_id,'payment_vouchers','create')
    and private.has_company_permission(candidate.company_id,'payments','approve')
    and private.has_company_permission(candidate.company_id,'integrations','manage') then
   v_company:=candidate.company_id; v_actor:=candidate.actor_id; v_branch:=candidate.branch_id;
   v_warehouse:=candidate.warehouse_id; v_period:=candidate.period_id; exit;
  end if;
 end loop;
 if v_company is null then raise exception 'purchase_import_test_fixture_unavailable'; end if;

 insert into integration_private.company_integrations(company_id,provider_key,display_name,environment,status,is_enabled,config_json)
 values(v_company,'generic_webhook','Purchase import contract test','sandbox','connected',true,'{}'::jsonb)
 returning id into v_integration;

 insert into public.suppliers(company_id,code,name,is_active)
 values(v_company,'TST-SUP-'||substr(gen_random_uuid()::text,1,10),'Integration Test Supplier',true)
 returning id into v_supplier;
 insert into public.parties(company_id,party_type,roles,code,first_name,full_name,supplier_id,is_active)
 select v_company,'supplier',array['supplier']::text[],s.code,s.name,s.name,s.id,true
 from public.suppliers s where s.id=v_supplier returning id into v_party;

 insert into public.products(company_id,code,name,unit,is_active)
 values(v_company,'TST-PRD-'||substr(gen_random_uuid()::text,1,10),'Integration Test Product','piece',true)
 returning id into v_product;

 insert into public.customers(company_id,code,name,is_active)
 values(v_company,'TST-CUS-'||substr(gen_random_uuid()::text,1,10),'Integration Test Customer',true)
 returning id into v_customer;
 insert into public.parties(company_id,party_type,roles,code,first_name,full_name,customer_id,is_active)
 select v_company,'customer',array['customer']::text[],c.code,c.name,c.name,c.id,true
 from public.customers c where c.id=v_customer returning id into v_customer_party;

 insert into integration_private.external_object_links(company_id,integration_id,entity_type,external_id,local_id)
 values(v_company,v_integration,'supplier',v_supplier_external,v_supplier),
       (v_company,v_integration,'customer',v_customer_external,v_customer),
       (v_company,v_integration,'product',v_product_external,v_product);

 insert into integration_private.financial_import_profiles(
  company_id,integration_id,default_branch_id,default_warehouse_id,default_period_id,is_enabled,mapping_version
 ) values(v_company,v_integration,v_branch,v_warehouse,null,true,1);

 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'purchase-import-'||gen_random_uuid()::text,'purchases.invoice.posted','webhook',
  jsonb_build_object('data',jsonb_build_object(
   'external_document_id',v_document_external,'supplier_external_id',v_supplier_external,
   'date',current_date::text,'currency',(select base_currency_code from public.company_settings where company_id=v_company),
   'items',jsonb_build_array(jsonb_build_object('external_product_id',v_product_external,'external_line_id','purchase-line-1','quantity',2,'unit_price',100))
  )),now()) returning id into v_event;

 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 if v_job.id is null then raise exception 'purchase_import_job_not_claimed'; end if;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 if coalesce((v_result->>'staged')::boolean,false) is not true then raise exception 'purchase_import_not_staged'; end if;
 v_doc:=(v_result->>'financial_document_id')::uuid;
 if public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result) is not true then
  raise exception 'purchase_import_job_finish_failed';
 end if;

 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document(v_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then
  raise exception 'atomic_purchase_import_failed:%',v_result;
 end if;
 if not exists(select 1 from public.purchases p where p.id=coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'purchase_id','')::uuid)
  and p.company_id=v_company and p.is_posted=true) then raise exception 'purchase_not_posted'; end if;
 if not exists(select 1 from integration_private.inbound_financial_documents d where d.id=v_doc and d.status='posted') then
  raise exception 'inbound_document_not_marked_posted';
 end if;
 v_result:=public.integration_import_financial_document(v_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'purchase_import_duplicate_not_detected'; end if;

 -- Sales invoice: cost is sourced from the exact FEFO batch layer, not provider input.
 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'sales-import-'||gen_random_uuid()::text,'sales.invoice.created','webhook',
  jsonb_build_object('data',jsonb_build_object(
   'external_document_id',v_sales_external,'customer_external_id',v_customer_external,
   'date',current_date::text,'currency',(select base_currency_code from public.company_settings where company_id=v_company),
   'items',jsonb_build_array(jsonb_build_object('external_product_id',v_product_external,
    'external_line_id','sales-line-1','quantity',1,'unit_price',150))
  )),now()) returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_sales_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document_v2(v_sales_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'sales_import_failed:%',v_result; end if;
 if not exists(select 1 from public.sales_invoice_items si
  where si.invoice_id=(v_result->>'invoice_id')::uuid and si.cost_per_unit_base=100
   and si.cost_currency_code=(select base_currency_code from public.company_settings where company_id=v_company)
   and si.integration_external_line_id=v_sales_external||':sales-line-1') then
  raise exception 'sales_cost_or_external_line_snapshot_mismatch';
 end if;
 if not exists(
  select 1 from public.stock_movements sm
  join public.stock_movement_batch_allocations a on a.stock_movement_id=sm.id
  where sm.reference_id=(v_result->>'invoice_id')::uuid and sm.type='sale_out'
   and a.direction='out' and a.quantity=1 and a.unit_cost=100
 ) then raise exception 'sales_batch_allocation_cost_mismatch'; end if;
 if not exists(
  select 1 from public.sales_invoices si
  join public.journal_details jd on jd.entry_id=si.journal_entry_id
  join public.chart_of_accounts a on a.id=jd.account_id
  where si.id=(v_result->>'invoice_id')::uuid and a.code='5000' and jd.debit=100
 ) then raise exception 'sales_cogs_journal_cost_mismatch'; end if;
 v_result:=public.integration_import_financial_document_v2(v_sales_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'sales_import_duplicate_not_detected'; end if;

 -- Sales return: source invoice + exact source line mapping and historical COGS reversal.
 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'sales-return-'||gen_random_uuid()::text,'sales.return.created','webhook',
  jsonb_build_object('data',jsonb_build_object(
   'external_document_id','test-sales-return-'||gen_random_uuid()::text,
   'original_external_document_id',v_sales_external,
   'items',jsonb_build_array(jsonb_build_object('external_line_id','sales-line-1','quantity',1))
  )),now()) returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_sales_return_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document_v2(v_sales_return_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'sales_return_import_failed:%',v_result; end if;
 if not exists(select 1 from public.sales_returns where id=(v_result->>'return_id')::uuid and journal_entry_id is not null) then
  raise exception 'sales_return_posting_missing';
 end if;
 v_result:=public.integration_import_financial_document_v2(v_sales_return_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'sales_return_duplicate_not_detected'; end if;


 -- An over-return must fail atomically: no return header, journal, stock movement or staged status change.
 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'sales-return-over-'||gen_random_uuid()::text,'sales.return.created','webhook',
  jsonb_build_object('data',jsonb_build_object(
   'external_document_id','test-sales-return-over-'||gen_random_uuid()::text,
   'original_external_document_id',v_sales_external,
   'items',jsonb_build_array(jsonb_build_object('external_line_id','sales-line-1','quantity',1))
  )),now()) returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_bad_return_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 begin
  perform public.integration_import_financial_document_v2(v_bad_return_doc);
 exception when others then v_failed:=true;
 end;
 if not v_failed then raise exception 'over_return_should_have_failed'; end if;
 if not exists(select 1 from integration_private.inbound_financial_documents
   where id=v_bad_return_doc and status in ('awaiting_mapping','ready') and local_document_id is null) then
  raise exception 'failed_return_did_not_rollback_staged_document';
 end if;

 -- Purchase return: source purchase line identity and remaining-quantity guard.
 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'purchase-return-'||gen_random_uuid()::text,'purchase.return.created','webhook',
  jsonb_build_object('data',jsonb_build_object(
   'external_document_id','test-purchase-return-'||gen_random_uuid()::text,
   'original_external_document_id',v_document_external,
   'items',jsonb_build_array(jsonb_build_object('external_line_id','purchase-line-1','quantity',1))
  )),now()) returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_purchase_return_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document_v2(v_purchase_return_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'purchase_return_import_failed:%',v_result; end if;
 if not exists(select 1 from public.purchase_returns where id=(v_result->>'return_id')::uuid and journal_entry_id is not null) then
  raise exception 'purchase_return_posting_missing';
 end if;
 v_result:=public.integration_import_financial_document_v2(v_purchase_return_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'purchase_return_duplicate_not_detected'; end if;

 -- Receipt and payment vouchers use mapped parties and the company bank account; no guessed counter-account.
 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'receipt-voucher-'||gen_random_uuid()::text,'receipt.voucher.created','webhook',
  jsonb_build_object('data',jsonb_build_object('external_document_id','test-receipt-'||gen_random_uuid()::text,
   'customer_external_id',v_customer_external,'date',current_date::text,'amount',10,
   'currency',(select base_currency_code from public.company_settings where company_id=v_company),'payment_method','bank')),now())
 returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_receipt_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document_v2(v_receipt_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'receipt_voucher_import_failed:%',v_result; end if;
 if not exists(select 1 from public.receipt_vouchers where id=(v_result->>'voucher_id')::uuid and status='posted' and journal_entry_id is not null) then
  raise exception 'receipt_voucher_not_posted';
 end if;
 v_result:=public.integration_import_financial_document_v2(v_receipt_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'receipt_voucher_duplicate_not_detected'; end if;

 perform set_config('request.jwt.claim.role','service_role',true);
 insert into integration_private.events(company_id,integration_id,event_key,event_type,source,payload,occurred_at)
 values(v_company,v_integration,'payment-voucher-'||gen_random_uuid()::text,'payment.voucher.created','webhook',
  jsonb_build_object('data',jsonb_build_object('external_document_id','test-payment-'||gen_random_uuid()::text,
   'supplier_external_id',v_supplier_external,'date',current_date::text,'amount',10,
   'currency',(select base_currency_code from public.company_settings where company_id=v_company),'payment_method','bank')),now())
 returning id into v_event;
 perform public.integration_worker_claim_inbound_jobs(25);
 select j.id,j.lock_token into v_job from integration_private.inbound_event_jobs j where j.event_id=v_event;
 v_result:=public.integration_worker_stage_financial_event(v_job.id,v_job.lock_token);
 v_payment_doc:=(v_result->>'financial_document_id')::uuid;
 perform public.integration_worker_finish_inbound_job(v_job.id,v_job.lock_token,'processed',null,null,v_result);
 perform set_config('request.jwt.claim.sub',v_actor::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',v_actor,'role','authenticated')::text,true);
 v_result:=public.integration_import_financial_document_v2(v_payment_doc);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'payment_voucher_import_failed:%',v_result; end if;
 if not exists(select 1 from public.payment_vouchers where id=(v_result->>'voucher_id')::uuid and status='posted' and journal_entry_id is not null) then
  raise exception 'payment_voucher_not_posted';
 end if;
 v_result:=public.integration_import_financial_document_v2(v_payment_doc);
 if coalesce((v_result->>'duplicate')::boolean,false) is not true then raise exception 'payment_voucher_duplicate_not_detected'; end if;

end $$;

rollback;
