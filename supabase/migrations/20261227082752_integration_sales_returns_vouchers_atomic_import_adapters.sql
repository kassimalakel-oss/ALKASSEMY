CREATE OR REPLACE FUNCTION public.integration_import_financial_document_v2(p_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_kind text; v_uid uuid:=auth.uid();
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 select document_kind into v_kind from integration_private.inbound_financial_documents where id=p_document_id;
 if not found then raise exception 'financial_document_not_found'; end if;
 case v_kind
  when 'purchase_invoice' then return public.integration_import_financial_document(p_document_id);
  when 'sales_invoice' then return public.integration_import_sales_invoice(p_document_id);
  when 'sales_return' then return public.integration_import_return_document(p_document_id);
  when 'purchase_return' then return public.integration_import_return_document(p_document_id);
  when 'receipt_voucher' then return public.integration_import_voucher_document(p_document_id);
  when 'payment_voucher' then return public.integration_import_voucher_document(p_document_id);
  else raise exception 'financial_document_kind_not_supported';
 end case;
end;
$function$


CREATE OR REPLACE FUNCTION public.integration_import_return_document(p_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_uid uuid:=auth.uid(); d integration_private.inbound_financial_documents%rowtype;
 cfg integration_private.financial_import_profiles%rowtype; v_data jsonb; v_kind text;
 v_source_ext text; v_source_id uuid; v_source_link_kind text; v_line_link_kind text;
 v_source_header record; v_item jsonb; v_items jsonb:='[]'::jsonb; v_line record;
 v_line_ext text; v_qty numeric; v_discount numeric; v_tax numeric; v_total numeric;
 v_payload jsonb; v_result jsonb; v_ext text;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 select * into d from integration_private.inbound_financial_documents where id=p_document_id for update;
 if not found then raise exception 'financial_document_not_found'; end if;
 if d.status='posted' and d.result_json<>'{}'::jsonb then return jsonb_set(d.result_json,'{duplicate}','true'::jsonb,true); end if;
 if d.status not in ('awaiting_mapping','ready') or d.document_kind not in ('sales_return','purchase_return') then
  raise exception 'return_document_not_importable';
 end if;
 if not private.has_company_permission(d.company_id,case when d.document_kind='sales_return' then 'sales' else 'purchases' end,'create') then
  raise exception 'return_create_permission_required' using errcode='42501';
 end if;
 select * into cfg from integration_private.financial_import_profiles where integration_id=d.integration_id
  and company_id=d.company_id and is_enabled;
 if not found then raise exception 'financial_import_profile_not_configured'; end if;
 v_data:=coalesce(d.payload->'data',d.payload->'object',d.payload);
 v_kind:=case when d.document_kind='sales_return' then 'sales' else 'purchase' end;
 v_source_link_kind:=case when v_kind='sales' then 'sales_invoice' else 'purchase_invoice' end;
 v_line_link_kind:=case when v_kind='sales' then 'sales_invoice_line' else 'purchase_invoice_line' end;
 v_source_ext:=coalesce(nullif(v_data->>'original_external_document_id',''),
  nullif(v_data->>'source_external_document_id',''),nullif(v_data->>'purchase_external_document_id',''));
 if v_source_ext is null or nullif(d.external_document_id,'') is null then raise exception 'return_source_and_external_ids_required'; end if;
 select local_id into v_source_id from integration_private.external_document_links
 where company_id=d.company_id and integration_id=d.integration_id and entity_kind=v_source_link_kind and external_id=v_source_ext;
 if v_source_id is null then raise exception 'return_source_document_mapping_not_found'; end if;
 if v_kind='sales' then
  select id,company_id,party_id,branch_id,warehouse_id,currency,exchange_rate,base_currency_code
   into v_source_header from public.sales_invoices where id=v_source_id and company_id=d.company_id and is_posted;
 else
  select id,company_id,party_id,branch_id,warehouse_id,currency,exchange_rate
   into v_source_header from public.purchases where id=v_source_id and company_id=d.company_id and is_posted;
 end if;
 if v_source_header.id is null then raise exception 'return_source_document_not_posted'; end if;
 if jsonb_typeof(v_data->'items')<>'array' or jsonb_array_length(v_data->'items')=0 then raise exception 'return_items_required'; end if;
 for v_item in select value from jsonb_array_elements(v_data->'items') loop
  v_line_ext:=nullif(v_item->>'external_line_id','');
  if v_line_ext is null then raise exception 'return_external_line_id_required'; end if;
  select local_id into v_ext from integration_private.external_document_links
   where company_id=d.company_id and integration_id=d.integration_id
    and entity_kind=v_line_link_kind and external_id=v_line_ext and parent_local_id=v_source_id;
  if v_ext is null then raise exception 'return_source_line_mapping_not_found:%',v_line_ext; end if;
  if v_kind='sales' then
   select id,product_id,product_name,quantity,unit_price,discount_amount,tax_amount,total
    into v_line from public.sales_invoice_items where id=v_ext::uuid and invoice_id=v_source_id for update;
  else
   select id,product_id,product_name,quantity,unit_price,discount_amount,tax_amount,total
    into v_line from public.purchase_items where id=v_ext::uuid and purchase_id=v_source_id for update;
  end if;
  if v_line.id is null or v_line.quantity<=0 then raise exception 'return_source_line_invalid'; end if;
  v_qty:=coalesce(nullif(v_item->>'quantity','')::numeric,0);
  if v_qty<=0 or v_qty>v_line.quantity then raise exception 'invalid_return_quantity'; end if;
  v_discount:=coalesce(v_line.discount_amount,0)*v_qty/v_line.quantity;
  v_tax:=coalesce(v_line.tax_amount,0)*v_qty/v_line.quantity;
  v_total:=v_qty*v_line.unit_price-v_discount+v_tax;
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
   'source_item_id',v_line.id,'product_id',v_line.product_id,'product_name',v_line.product_name,
   'quantity',v_qty,'unit_price',v_line.unit_price,'discount_amount',v_discount,
   'tax_amount',v_tax,'total',v_total,'reason',nullif(v_item->>'reason','')));
 end loop;
 v_payload:=jsonb_build_object('header',jsonb_build_object(
  'company_id',d.company_id,'branch_id',v_source_header.branch_id,'warehouse_id',v_source_header.warehouse_id,
  'party_id',v_source_header.party_id,
  case when v_kind='sales' then 'original_invoice_id' else 'purchase_id' end,v_source_id,
  'period_id',null,'cash_box_id',null,'return_date',current_date,
  'currency',v_source_header.currency,'exchange_rate',v_source_header.exchange_rate,
  'created_by',v_uid,'reason',nullif(v_data->>'reason','')
 ),'items',v_items);
 perform set_config('app.integration_source_integration_id',d.integration_id::text,true);
 if v_kind='sales' then v_result:=public.sync_sales_return_create_v1(p_document_id,v_payload);
 else v_result:=public.sync_purchase_return_create_v1(p_document_id,v_payload); end if;
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'atomic_return_import_failed'; end if;
 insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id,parent_local_id)
 values(d.company_id,d.integration_id,d.document_kind,d.external_document_id,
  coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'return_id','')::uuid),v_source_id)
 on conflict(integration_id,entity_kind,external_id) do nothing;
 update integration_private.inbound_financial_documents set status='posted',
  local_document_id=coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'return_id','')::uuid),
  mapping_version=cfg.mapping_version,result_json=v_result,posted_at=now(),updated_at=now(),error_code=null
 where id=d.id;
 return v_result||jsonb_build_object('imported_from_integration',true,'external_document_id',d.external_document_id);
end;
$function$


CREATE OR REPLACE FUNCTION public.integration_import_sales_invoice(p_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_uid uuid:=auth.uid(); d integration_private.inbound_financial_documents%rowtype;
 ci integration_private.company_integrations%rowtype; cfg integration_private.financial_import_profiles%rowtype;
 v_data jsonb; v_raw jsonb; v_items jsonb:='[]'::jsonb; v_item jsonb; v_payload jsonb; v_result jsonb;
 v_ext text; v_line_ext text; v_customer_id uuid; v_party_id uuid; v_product_id uuid; v_product_name text;
 v_date date; v_due date; v_currency text; v_base text; v_rate numeric; v_paid numeric:=0;
 v_method text; v_qty numeric; v_price numeric; v_disc_pct numeric; v_disc numeric; v_tax_rate numeric;
 v_subtotal numeric:=0; v_line_disc numeric:=0; v_line_tax numeric:=0; v_header_disc numeric:=0;
 v_discount_pct numeric:=0; v_discount numeric:=0; v_bonus_pct numeric:=0; v_bonus numeric:=0;
 v_after numeric:=0; v_taxable_ratio numeric:=0; v_tax numeric:=0; v_total numeric:=0;
 v_cost numeric; v_offset numeric; v_ord bigint; v_stock record; v_idx integer:=0;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 select * into d from integration_private.inbound_financial_documents where id=p_document_id for update;
 if not found then raise exception 'financial_document_not_found'; end if;
 if d.status='posted' and d.result_json<>'{}'::jsonb then return jsonb_set(d.result_json,'{duplicate}','true'::jsonb,true); end if;
 if d.document_kind<>'sales_invoice' or d.status not in ('awaiting_mapping','ready') then raise exception 'sales_invoice_not_importable'; end if;
 if not private.has_company_permission(d.company_id,'sales','create') then raise exception 'sales_create_permission_required' using errcode='42501'; end if;
 select * into ci from integration_private.company_integrations where id=d.integration_id and company_id=d.company_id and is_enabled
  and status in ('connected','configured','degraded');
 if not found then raise exception 'integration_not_enabled'; end if;
 select * into cfg from integration_private.financial_import_profiles where integration_id=d.integration_id and company_id=d.company_id and is_enabled;
 if not found then raise exception 'financial_import_profile_not_configured'; end if;
 v_data:=coalesce(d.payload->'data',d.payload->'object',d.payload);
 v_ext:=coalesce(nullif(v_data->>'customer_external_id',''),nullif(v_data->>'party_external_id',''));
 if v_ext is null or nullif(d.external_document_id,'') is null then raise exception 'external_document_and_customer_ids_required'; end if;
 select el.local_id,p.id into v_customer_id,v_party_id
 from integration_private.external_object_links el join public.parties p
  on p.customer_id=el.local_id and p.company_id=d.company_id
 where el.integration_id=d.integration_id and el.company_id=d.company_id
  and el.entity_type='customer' and el.external_id=v_ext and p.is_active
  and ('customer'=any(coalesce(p.roles,array[]::text[])) or p.party_type='customer') limit 1;
 if v_party_id is null then raise exception 'customer_external_mapping_not_found'; end if;
 v_date:=nullif(v_data->>'date','')::date;
 if v_date is null then raise exception 'document_date_required'; end if;
 -- Batch layers are a current inventory snapshot; backdated imports are refused until the stock ledger has effective dates.
 if v_date<>current_date then raise exception 'sales_import_requires_current_inventory_date'; end if;
 v_due:=nullif(v_data->>'due_date','')::date;
 select coalesce(nullif(cs.base_currency_code,''),cur.code) into v_base
 from public.company_settings cs left join public.currencies cur on cur.id=cs.base_currency_id where cs.company_id=d.company_id limit 1;
 if v_base is null or btrim(v_base)='' then raise exception 'company_base_currency_missing'; end if;
 v_currency:=upper(coalesce(nullif(v_data->>'currency',''),v_base));
 if length(v_currency)<>3 then raise exception 'invalid_document_currency'; end if;
 if v_currency=v_base then v_rate:=1; else
  v_rate:=private.resolve_company_exchange_rate(d.company_id,v_base,v_currency,
   (v_date::timestamp+interval '1 day'-interval '1 microsecond') at time zone 'UTC','SPOT');
 end if;
 if v_rate is null or v_rate<=0 then raise exception 'company_exchange_rate_unavailable'; end if;
 v_raw:=v_data->'items';
 if jsonb_typeof(v_raw)<>'array' or jsonb_array_length(v_raw)=0 then raise exception 'sales_invoice_items_required'; end if;
 v_discount_pct:=coalesce(nullif(v_data->>'discount_percent','')::numeric,0);
 v_bonus_pct:=coalesce(nullif(v_data->>'bonus_percent','')::numeric,0);
 v_bonus:=coalesce(nullif(v_data->>'bonus_amount','')::numeric,0);
 v_tax_rate:=coalesce(nullif(v_data->>'tax_rate','')::numeric,0);
 v_paid:=coalesce(nullif(v_data->>'paid_amount','')::numeric,0);
 if v_discount_pct<0 or v_discount_pct>100 or v_bonus_pct<0 or v_bonus_pct>100 or v_bonus<0 or v_tax_rate<0 or v_paid<0 then
  raise exception 'invalid_sales_invoice_amounts';
 end if;
 for v_item in select value from jsonb_array_elements(v_raw) loop
  v_ext:=coalesce(nullif(v_item->>'external_product_id',''),nullif(v_item->>'product_external_id',''));
  v_line_ext:=nullif(v_item->>'external_line_id','');
  if v_ext is null or v_line_ext is null then raise exception 'external_product_and_line_ids_required'; end if;
  select el.local_id,p.name into v_product_id,v_product_name
  from integration_private.external_object_links el join public.products p on p.id=el.local_id and p.company_id=d.company_id
  where el.integration_id=d.integration_id and el.company_id=d.company_id
   and el.entity_type='product' and el.external_id=v_ext and p.is_active limit 1;
  if v_product_id is null then raise exception 'product_external_mapping_not_found:%',v_ext; end if;
  v_qty:=coalesce(nullif(v_item->>'quantity','')::numeric,0);
  v_price:=coalesce(nullif(v_item->>'unit_price','')::numeric,0);
  v_disc_pct:=coalesce(nullif(v_item->>'discount_percent','')::numeric,0);
  v_disc:=coalesce(nullif(v_item->>'discount_amount','')::numeric,0);
  v_tax_rate:=coalesce(nullif(v_item->>'tax_rate','')::numeric,v_tax_rate);
  if v_tax_rate<=0 then v_tax_rate:=coalesce(nullif(v_data->>'tax_rate','')::numeric,0); end if;
  if v_qty<=0 or v_price<0 or v_disc_pct<0 or v_disc_pct>100 or v_disc<0 or v_disc>v_qty*v_price or v_tax_rate<0 then
   raise exception 'invalid_sales_invoice_line';
  end if;
  if v_disc<=0 then v_disc:=v_qty*v_price*v_disc_pct/100; end if;
  v_items:=v_items||jsonb_build_array(jsonb_build_object(
   'product_id',v_product_id,'product_name',v_product_name,'external_line_id',v_line_ext,
   'quantity',v_qty,'unit_price',v_price,'discount_percent',v_disc_pct,'discount_amount',v_disc,
   'tax_rate',v_tax_rate,'expiry_date',nullif(v_item->>'expiry_date','')));
 end loop;
 -- Lock product balances in a stable order before computing a deterministic FEFO allocation preview.
 for v_stock in select distinct (value->>'product_id')::uuid product_id from jsonb_array_elements(v_items) order by 1 loop
  insert into public.product_stock(company_id,product_id,warehouse_id,quantity,updated_at)
   values(d.company_id,v_stock.product_id,cfg.default_warehouse_id,0,now())
   on conflict(company_id,product_id,warehouse_id) do nothing;
  perform 1 from public.product_stock where company_id=d.company_id and product_id=v_stock.product_id
   and warehouse_id=cfg.default_warehouse_id for update;
 end loop;
 for v_item,v_ord in select value,ordinality from jsonb_array_elements(v_items) with ordinality order by ordinality loop
  v_idx:=v_ord::integer;
  v_qty:=(v_item->>'quantity')::numeric;
  v_product_id:=(v_item->>'product_id')::uuid;
  select coalesce(sum((x.value->>'quantity')::numeric),0) into v_offset
  from jsonb_array_elements(v_items) with ordinality x(value,ord)
  where x.ord<v_ord and (x.value->>'product_id')::uuid=v_product_id;
  v_cost:=private.integration_batch_cost_for_outflow(d.company_id,v_product_id,cfg.default_warehouse_id,v_qty,v_offset);
  v_items:=jsonb_set(v_items,array[(v_ord-1)::text],v_item||jsonb_build_object('cost_per_unit_base',v_cost,'cost_currency_code',v_base),false);
 end loop;
 -- Recompute all totals exactly as the atomic ERP sales function does.
 for v_item in select value from jsonb_array_elements(v_items) loop
  v_qty:=(v_item->>'quantity')::numeric; v_price:=(v_item->>'unit_price')::numeric;
  v_disc:=(v_item->>'discount_amount')::numeric; v_tax_rate:=(v_item->>'tax_rate')::numeric;
  v_subtotal:=v_subtotal+v_qty*v_price; v_line_disc:=v_line_disc+v_disc;
  v_line_tax:=v_line_tax+(v_qty*v_price-v_disc)*(v_tax_rate/100);
 end loop;
 v_header_disc:=(v_subtotal-v_line_disc)*(v_discount_pct/100);
 v_discount:=v_line_disc+v_header_disc; v_after:=v_subtotal-v_discount;
 if v_bonus<=0 then v_bonus:=v_after*(v_bonus_pct/100); end if;
 if v_bonus<0 or v_bonus>v_after then raise exception 'sales_bonus_exceeds_net'; end if;
 v_taxable_ratio:=case when v_subtotal-v_line_disc>0 then (v_after-v_bonus)/(v_subtotal-v_line_disc) else 0 end;
 v_tax:=v_line_tax*v_taxable_ratio; v_total:=v_after-v_bonus+v_tax;
 if v_paid>v_total+0.01 then raise exception 'paid_amount_exceeds_invoice_total'; end if;
 v_method:=case when v_paid=0 then 'credit' else coalesce(nullif(v_data->>'payment_method',''),'') end;
 if v_method not in ('cash','bank','credit') or (v_paid>0 and v_method='credit') then raise exception 'explicit_payment_method_required'; end if;
 if v_paid>0 and v_method='cash' and cfg.default_cash_box_id is null then raise exception 'cash_box_mapping_required_for_paid_sales_invoice'; end if;
 v_payload:=jsonb_build_object('header',jsonb_build_object(
  'company_id',d.company_id,'branch_id',cfg.default_branch_id,'warehouse_id',cfg.default_warehouse_id,
  'party_id',v_party_id,'period_id',cfg.default_period_id,'cash_box_id',cfg.default_cash_box_id,
  'cost_center_id',cfg.default_cost_center_id,'date',v_date,'due_date',v_due,'currency',v_currency,
  'exchange_rate',v_rate,'payment_method',v_method,'paid_amount',v_paid,
  'discount_percent',v_discount_pct,'bonus_percent',v_bonus_pct,'bonus_amount',v_bonus,
  'tax_rate',coalesce(nullif(v_data->>'tax_rate','')::numeric,0),'requested_status','confirmed',
  'created_by',v_uid,'base_currency_code',v_base,'subtotal',v_subtotal,
  'discount_amount',v_discount,'tax_amount',v_tax,'total_amount',v_total,'notes',nullif(v_data->>'notes','')
 ),'items',v_items);
 perform set_config('app.integration_source_integration_id',d.integration_id::text,true);
 v_result:=public.sync_sales_invoice_create_v1(p_document_id,v_payload);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'atomic_sales_import_failed'; end if;
 insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id)
 values(d.company_id,d.integration_id,'sales_invoice',d.external_document_id,
  coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'invoice_id','')::uuid))
 on conflict(integration_id,entity_kind,external_id) do nothing;
 insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id,parent_local_id)
 select d.company_id,d.integration_id,'sales_invoice_line',si.integration_external_line_id,si.id,si.invoice_id
 from public.sales_invoice_items si
 where si.invoice_id=coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'invoice_id','')::uuid)
  and si.integration_external_line_id is not null
 on conflict(integration_id,entity_kind,external_id) do nothing;
 update integration_private.inbound_financial_documents set status='posted',
  local_document_id=coalesce(nullif(v_result->>'document_id','')::uuid,nullif(v_result->>'invoice_id','')::uuid),
  mapping_version=cfg.mapping_version,result_json=v_result,posted_at=now(),updated_at=now(),error_code=null
 where id=d.id;
 return v_result||jsonb_build_object('imported_from_integration',true,'external_document_id',d.external_document_id,
  'cost_method','historical_fefo_batch_layers');
end;
$function$


CREATE OR REPLACE FUNCTION public.integration_import_voucher_document(p_document_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 v_uid uuid:=auth.uid(); d integration_private.inbound_financial_documents%rowtype;
 cfg integration_private.financial_import_profiles%rowtype; v_data jsonb; v_kind text;
 v_party_ext text; v_party_id uuid; v_party_name text; v_date date; v_currency text; v_base text;
 v_rate numeric; v_amount numeric; v_method text; v_payload jsonb; v_result jsonb;
 v_party_entity text; v_external_kind text;
begin
 if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
 select * into d from integration_private.inbound_financial_documents where id=p_document_id for update;
 if not found then raise exception 'financial_document_not_found'; end if;
 if d.status='posted' and d.result_json<>'{}'::jsonb then return jsonb_set(d.result_json,'{duplicate}','true'::jsonb,true); end if;
 if d.status not in ('awaiting_mapping','ready') or d.document_kind not in ('receipt_voucher','payment_voucher') then
  raise exception 'voucher_document_not_importable';
 end if;
 v_kind:=case when d.document_kind='receipt_voucher' then 'receipt' else 'payment' end;
 if not private.has_company_permission(d.company_id,case when v_kind='receipt' then 'receipt_vouchers' else 'payment_vouchers' end,'create') then
  raise exception 'voucher_create_permission_required' using errcode='42501';
 end if;
 select * into cfg from integration_private.financial_import_profiles where integration_id=d.integration_id
  and company_id=d.company_id and is_enabled;
 if not found then raise exception 'financial_import_profile_not_configured'; end if;
 v_data:=coalesce(d.payload->'data',d.payload->'object',d.payload);
 v_party_entity:=case when v_kind='receipt' then 'customer' else 'supplier' end;
 v_party_ext:=coalesce(nullif(v_data->>'party_external_id',''),
  nullif(v_data->>(v_party_entity||'_external_id'),''));
 if v_party_ext is null then raise exception 'voucher_party_external_id_required'; end if;
 select el.local_id,p.full_name into v_party_id,v_party_name
 from integration_private.external_object_links el
 join public.parties p on p.company_id=d.company_id and
  ((v_party_entity='customer' and p.customer_id=el.local_id) or (v_party_entity='supplier' and p.supplier_id=el.local_id))
 where el.integration_id=d.integration_id and el.company_id=d.company_id
  and el.entity_type=v_party_entity and el.external_id=v_party_ext and p.is_active limit 1;
 if v_party_id is null then raise exception 'voucher_party_external_mapping_not_found'; end if;
 v_date:=coalesce(nullif(v_data->>'date','')::date,current_date);
 v_amount:=coalesce(nullif(v_data->>'amount','')::numeric,0);
 v_method:=coalesce(nullif(v_data->>'payment_method',''),'');
 if v_amount<=0 or v_method not in ('cash','bank','bank_transfer','check','credit_card') then
  raise exception 'invalid_voucher_amount_or_payment_method';
 end if;
 if v_method='cash' and cfg.default_cash_box_id is null then raise exception 'cash_box_mapping_required_for_voucher'; end if;
 select coalesce(nullif(cs.base_currency_code,''),cur.code) into v_base
 from public.company_settings cs left join public.currencies cur on cur.id=cs.base_currency_id
 where cs.company_id=d.company_id limit 1;
 if v_base is null or btrim(v_base)='' then raise exception 'company_base_currency_missing'; end if;
 v_currency:=upper(coalesce(nullif(v_data->>'currency',''),v_base));
 if v_currency=v_base then v_rate:=1; else
  v_rate:=private.resolve_company_exchange_rate(d.company_id,v_base,v_currency,
   (v_date::timestamp+interval '1 day'-interval '1 microsecond') at time zone 'UTC','SPOT');
 end if;
 if v_rate is null or v_rate<=0 then raise exception 'company_exchange_rate_unavailable'; end if;
 v_payload:=jsonb_build_object('header',jsonb_build_object(
  'company_id',d.company_id,'branch_id',cfg.default_branch_id,'party_id',v_party_id,
  'period_id',cfg.default_period_id,'cash_box_id',case when v_method='cash' then cfg.default_cash_box_id else null end,
  'cost_center_id',cfg.default_cost_center_id,'date',v_date,'amount',v_amount,
  'currency',v_currency,'exchange_rate',v_rate,'payment_method',v_method,
  'created_by',v_uid,'party_name',v_party_name,
  'reference_number',nullif(v_data->>'reference_number',''),
  'bank_name',nullif(v_data->>'bank_name',''),'notes',nullif(v_data->>'notes','')
 ));
 perform set_config('app.integration_source_integration_id',d.integration_id::text,true);
 v_result:=public.sync_voucher_create_core_v1(p_document_id,v_payload,v_kind);
 if coalesce((v_result->>'success')::boolean,false) is not true then raise exception 'atomic_voucher_import_failed'; end if;
 insert into integration_private.external_document_links(company_id,integration_id,entity_kind,external_id,local_id)
 values(d.company_id,d.integration_id,d.document_kind,d.external_document_id,
  (v_result->>'voucher_id')::uuid)
 on conflict(integration_id,entity_kind,external_id) do nothing;
 update integration_private.inbound_financial_documents set status='posted',
  local_document_id=(v_result->>'voucher_id')::uuid,mapping_version=cfg.mapping_version,
  result_json=v_result,posted_at=now(),updated_at=now(),error_code=null
 where id=d.id;
 return v_result||jsonb_build_object('imported_from_integration',true,'external_document_id',d.external_document_id);
end;
$function$


revoke all on function public.integration_import_sales_invoice(uuid) from public,anon,service_role;
revoke all on function public.integration_import_return_document(uuid) from public,anon,service_role;
revoke all on function public.integration_import_voucher_document(uuid) from public,anon,service_role;
revoke all on function public.integration_import_financial_document_v2(uuid) from public,anon,service_role;
grant execute on function public.integration_import_sales_invoice(uuid) to authenticated;
grant execute on function public.integration_import_return_document(uuid) to authenticated;
grant execute on function public.integration_import_voucher_document(uuid) to authenticated;
grant execute on function public.integration_import_financial_document_v2(uuid) to authenticated;
