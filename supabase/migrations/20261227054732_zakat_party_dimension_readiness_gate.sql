CREATE OR REPLACE FUNCTION zakat_private.party_dimension_audit(p_company_id uuid, p_as_of date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'zakat_private', 'pg_temp'
AS $function$
WITH company_base AS (
  SELECT upper(currency_code) AS base_currency
  FROM public.companies WHERE id=p_company_id
),
control_accounts AS (
  SELECT DISTINCT a.id,a.code,a.name,a.normal_balance
  FROM public.chart_of_accounts a
  WHERE a.company_id=p_company_id
    AND (
      a.code IN ('1300','2100')
      OR a.id IN (
        SELECT p.customer_account_id FROM public.parties p
         WHERE p.company_id=p_company_id AND p.customer_account_id IS NOT NULL
        UNION
        SELECT p.supplier_account_id FROM public.parties p
         WHERE p.company_id=p_company_id AND p.supplier_account_id IS NOT NULL
      )
    )
),
unassigned_lines AS (
  SELECT a.id account_id,a.code,a.name,a.normal_balance,
    jd.id detail_id,jd.entry_id,je.date,je.reference,
    upper(coalesce(jd.currency_code,je.currency_code,je.currency,b.base_currency)) line_currency,
    CASE
      WHEN jd.base_currency_debit IS NOT NULL THEN jd.base_currency_debit
      WHEN coalesce(jd.debit,0)=0 THEN 0
      WHEN upper(coalesce(jd.currency_code,je.currency_code,je.currency,b.base_currency))=b.base_currency THEN jd.debit
      WHEN coalesce(jd.exchange_rate,je.exchange_rate)>0 THEN jd.debit*coalesce(jd.exchange_rate,je.exchange_rate)
      ELSE NULL
    END base_debit,
    CASE
      WHEN jd.base_currency_credit IS NOT NULL THEN jd.base_currency_credit
      WHEN coalesce(jd.credit,0)=0 THEN 0
      WHEN upper(coalesce(jd.currency_code,je.currency_code,je.currency,b.base_currency))=b.base_currency THEN jd.credit
      WHEN coalesce(jd.exchange_rate,je.exchange_rate)>0 THEN jd.credit*coalesce(jd.exchange_rate,je.exchange_rate)
      ELSE NULL
    END base_credit,
    (
      upper(coalesce(jd.currency_code,je.currency_code,je.currency,b.base_currency))<>b.base_currency
      AND coalesce(jd.exchange_rate,je.exchange_rate) IS NULL
      AND (
        (jd.base_currency_debit IS NULL AND coalesce(jd.debit,0)<>0)
        OR (jd.base_currency_credit IS NULL AND coalesce(jd.credit,0)<>0)
      )
    ) missing_fx
  FROM control_accounts a
  JOIN public.journal_details jd ON jd.account_id=a.id AND jd.party_id IS NULL
  JOIN public.journal_entries je ON je.id=jd.entry_id
  CROSS JOIN company_base b
  WHERE je.company_id=p_company_id
    AND je.is_posted=true
    AND NOT coalesce(je.is_deleted,false)
    AND je.date<=p_as_of
),
account_audit AS (
  SELECT account_id,code,name,normal_balance,
    count(*) line_count,
    count(*) FILTER (WHERE missing_fx) missing_fx_count,
    sum(CASE WHEN base_debit IS NOT NULL AND base_credit IS NOT NULL
      THEN CASE WHEN lower(coalesce(normal_balance,'debit'))='credit'
        THEN base_credit-base_debit ELSE base_debit-base_credit END
      ELSE 0 END) unassigned_balance
  FROM unassigned_lines
  GROUP BY account_id,code,name,normal_balance
),
material AS (
  SELECT * FROM account_audit
  WHERE abs(coalesce(unassigned_balance,0))>0.01 OR missing_fx_count>0
)
SELECT jsonb_build_object(
  'has_unassigned_open_balance',EXISTS(SELECT 1 FROM material),
  'unassigned_control_account_count',(SELECT count(*) FROM material),
  'unassigned_party_line_count',(SELECT coalesce(sum(line_count),0) FROM material),
  'missing_fx_count',(SELECT coalesce(sum(missing_fx_count),0) FROM material),
  'unassigned_net_balance',(SELECT coalesce(sum(unassigned_balance),0) FROM material),
  'accounts',coalesce((
    SELECT jsonb_agg(jsonb_build_object(
      'account_id',account_id,'code',code,'name',name,
      'missing_party_line_count',line_count,
      'missing_fx_count',missing_fx_count,
      'unassigned_balance',round(unassigned_balance,6)
    ) ORDER BY code,name) FROM material
  ),'[]'::jsonb)
);
$function$;

CREATE OR REPLACE FUNCTION public.get_company_zakat_source_snapshot(p_company_id uuid, p_profile_id uuid, p_as_of date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'zakat_private', 'auth', 'pg_temp'
AS $function$
declare
 v_catalog jsonb;v_item jsonb;v_lines jsonb:='[]'::jsonb;
 v_unclassified_accounts integer:=0;v_unclassified_inventory integer:=0;
 v_assets numeric:=0;v_liabilities numeric:=0;v_adjustments numeric:=0;
 v_ready boolean:=true;v_controlled_accounts uuid[]:='{}';v_amount numeric;v_treatment text;v_party_audit jsonb;
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Authentication required';end if;
 v_catalog:=public.get_company_zakat_source_catalog(p_company_id,p_profile_id,p_as_of);
 v_party_audit:=zakat_private.party_dimension_audit(p_company_id,p_as_of);
 select coalesce(array_agg(distinct inventory_control_account_id) filter(where inventory_control_account_id is not null),'{}')
 into v_controlled_accounts from zakat_private.source_classifications
 where company_id=p_company_id and profile_id=p_profile_id and source_type='inventory_category'
  and is_active and treatment in ('included','deducted');

 for v_item in select value from jsonb_array_elements(v_catalog->'accounts') loop
  if (v_item->>'source_account_id')::uuid=any(v_controlled_accounts) then continue;end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) and
   (coalesce((v_item->>'balance_amount')::numeric,0)<>0 or coalesce((v_item->>'missing_fx_count')::integer,0)>0) then
   v_unclassified_accounts:=v_unclassified_accounts+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue;end if;
  v_treatment:=v_item->>'treatment';v_amount:=coalesce((v_item->>'balance_amount')::numeric,0);
  if v_treatment in ('included','deducted') and ((v_item->>'balance_amount') is null or v_amount<0) then v_ready:=false;continue;end if;
  if v_treatment='included' then v_assets:=v_assets+v_amount;
  elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;
  elsif v_treatment='manual_adjustment' then v_adjustments:=v_adjustments+v_amount;end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','account:'||(v_item->>'code'),'category',v_item->>'zakat_category_key',
   'source_table','journal_details','source_record_id',null,'source_account_id',v_item->>'source_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,'exchange_rate',1,
   'base_amount',v_amount,'treatment',v_treatment,'treatment_reference',v_item->>'name',
   'valuation_method',v_item->>'valuation_method','valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 for v_item in select value from jsonb_array_elements(v_catalog->'inventory_categories') loop
  if not coalesce((v_item->>'is_classified')::boolean,false) and
   (coalesce((v_item->>'quantity')::numeric,0)<>0 or coalesce((v_item->>'unresolved_positions')::integer,0)>0) then
   v_unclassified_inventory:=v_unclassified_inventory+1;v_ready:=false;continue;
  end if;
  if not coalesce((v_item->>'is_classified')::boolean,false) or not coalesce((v_item->>'is_active')::boolean,false) then continue;end if;
  v_treatment:=v_item->>'treatment';
  if v_treatment in ('included','deducted') and not coalesce((v_item->>'valuation_complete')::boolean,false) then v_ready:=false;continue;end if;
  v_amount:=coalesce((v_item->>'inventory_value')::numeric,0);
  if v_treatment='included' then v_assets:=v_assets+v_amount;elsif v_treatment='deducted' then v_liabilities:=v_liabilities+v_amount;end if;
  v_lines:=v_lines||jsonb_build_array(jsonb_build_object(
   'line_code','inventory:'||(v_item->>'category_key'),'category',v_item->>'zakat_category_key',
   'source_table','product_stock','source_record_id',null,'source_account_id',v_item->>'inventory_control_account_id',
   'source_currency_code',v_catalog->>'base_currency_code','source_amount',v_amount,'exchange_rate',1,
   'base_amount',v_amount,'treatment',v_treatment,'treatment_reference',v_item->>'category_key',
   'valuation_method',v_item->>'valuation_method','valuation_date',p_as_of,'notes',v_item->>'notes'
  ));
 end loop;
 if jsonb_array_length(v_lines)=0 then v_ready:=false;end if;
 if coalesce((v_party_audit->>'has_unassigned_open_balance')::boolean,false) then
  v_ready:=false;
 end if;
 return v_catalog||jsonb_build_object('ready_for_calculation',v_ready,
  'unclassified_account_count',v_unclassified_accounts,'unclassified_inventory_category_count',v_unclassified_inventory,
  'source_line_count',jsonb_array_length(v_lines),
  'eligible_assets',round(v_assets,6),'deductible_liabilities',round(v_liabilities,6),
  'adjustments',round(v_adjustments,6),'zakatable_base',greatest(round(v_assets-v_liabilities+v_adjustments,6),0),
  'source_lines',v_lines,'party_dimension_audit',v_party_audit);
end;
$function$;



REVOKE ALL ON FUNCTION zakat_private.party_dimension_audit(uuid,date) FROM PUBLIC,anon,authenticated;
