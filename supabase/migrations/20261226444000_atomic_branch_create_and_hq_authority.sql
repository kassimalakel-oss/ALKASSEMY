CREATE OR REPLACE FUNCTION private.guard_company_branch_scope_and_headquarters()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $branch_scope$
DECLARE
  v_parent_company uuid;
BEGIN
  IF TG_OP='UPDATE'
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND (
       NEW.id IS DISTINCT FROM OLD.id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='معرّف الفرع وتاريخ إنشائه حقول ثابتة لا يمكن تعديلها';
  END IF;

  IF current_setting('request.jwt.claim.role',true)='authenticated'
     AND (
       (TG_OP='INSERT' AND COALESCE(NEW.is_headquarters,false))
       OR (TG_OP='UPDATE' AND (
         NEW.is_headquarters IS DISTINCT FROM OLD.is_headquarters
         OR (
           COALESCE(OLD.is_headquarters,false)
           AND COALESCE(OLD.is_active,false)
           AND NOT COALESCE(NEW.is_active,false)
         )
       ))
     )
     AND NOT (
       private.is_company_admin(NEW.company_id)
       OR private.has_company_permission(NEW.company_id,'settings','manage_company')
     ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='تغيير المقر الرئيسي أو تعطيله يتطلب صلاحية إدارة الشركة';
  END IF;

  IF TG_OP='UPDATE'
     AND NEW.company_id IS DISTINCT FROM OLD.company_id
     AND current_setting('request.jwt.claim.role',true)='authenticated'
     AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',
      MESSAGE='لا يمكن نقل فرع من شركة إلى شركة أخرى';
  END IF;

  IF NEW.parent_branch_id IS NOT NULL THEN
    IF NEW.parent_branch_id IS NOT DISTINCT FROM NEW.id THEN
      RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='لا يمكن جعل الفرع أباً لنفسه';
    END IF;
    SELECT b.company_id INTO v_parent_company
    FROM public.company_branches b
    WHERE b.id=NEW.parent_branch_id;
    IF NOT FOUND OR v_parent_company IS DISTINCT FROM NEW.company_id THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='الفرع الأب يجب أن يتبع الشركة نفسها';
    END IF;

    IF NEW.id IS NOT NULL AND EXISTS (
      WITH RECURSIVE parent_chain(id,parent_branch_id) AS (
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        WHERE b.id=NEW.parent_branch_id AND b.company_id=NEW.company_id
        UNION
        SELECT b.id,b.parent_branch_id
        FROM public.company_branches b
        JOIN parent_chain pc ON b.id=pc.parent_branch_id
        WHERE b.company_id=NEW.company_id
      )
      SELECT 1 FROM parent_chain WHERE id=NEW.id
    ) THEN
      RAISE EXCEPTION USING ERRCODE='23514',
        MESSAGE='تعيين الفرع الأب سيؤدي إلى دورة في هيكل الفروع';
    END IF;
  END IF;

  IF TG_OP='UPDATE'
     AND COALESCE(OLD.is_headquarters,false)
     AND COALESCE(OLD.is_active,false)
     AND NOT COALESCE(NEW.is_active,false) THEN
    NEW.is_headquarters=false;
  END IF;

  IF COALESCE(NEW.is_headquarters,false) AND NOT COALESCE(NEW.is_active,false) THEN
    RAISE EXCEPTION USING ERRCODE='23514',
      MESSAGE='لا يمكن اعتماد فرع غير نشط كمقر رئيسي';
  END IF;

  IF COALESCE(NEW.is_headquarters,false) THEN
    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended('company-headquarters:'||NEW.company_id::text,0)
    );
    UPDATE public.company_branches
    SET is_headquarters=false,updated_at=now()
    WHERE company_id=NEW.company_id
      AND id IS DISTINCT FROM NEW.id
      AND COALESCE(is_headquarters,false);
  END IF;

  RETURN NEW;
END;
$branch_scope$;

CREATE OR REPLACE FUNCTION public.create_company_branch_v1(
  p_company_id uuid,
  p_branch_data jsonb
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $create_branch$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_company_id uuid;
  v_branch_id uuid;
  v_parent_branch_id uuid;
  v_is_company_manager boolean;
  v_is_headquarters boolean;
  v_make_default boolean;
  v_code text;
  v_name text;
BEGIN
  IF v_actor_id IS NULL OR p_company_id IS NULL
     OR p_branch_data IS NULL OR jsonb_typeof(p_branch_data)<>'object' THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='جلسة المستخدم وبيانات الفرع مطلوبة';
  END IF;

  IF NOT private.is_platform_admin() THEN
    SELECT up.company_id INTO v_actor_company_id
    FROM public.user_profiles up
    WHERE up.id=v_actor_id AND COALESCE(up.is_active,false);
    IF NOT FOUND OR v_actor_company_id IS DISTINCT FROM p_company_id THEN
      RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='لا يمكن إنشاء فرع خارج الشركة المرتبطة بالمستخدم';
    END IF;
  END IF;

  v_is_company_manager :=
    private.is_company_admin(p_company_id)
    OR private.has_company_permission(p_company_id,'settings','manage_company');

  IF NOT (
    v_is_company_manager
    OR private.has_company_permission(p_company_id,'branches','create')
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='صلاحية إنشاء الفروع مطلوبة';
  END IF;

  v_code:=NULLIF(btrim(p_branch_data->>'code'),'');
  v_name:=NULLIF(btrim(p_branch_data->>'name'),'');
  IF v_code IS NULL OR v_name IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='رمز الفرع واسمه مطلوبان';
  END IF;

  v_is_headquarters:=COALESCE((p_branch_data->>'is_headquarters')::boolean,false);
  IF v_is_headquarters AND NOT v_is_company_manager THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='تعيين المقر الرئيسي يتطلب صلاحية إدارة الشركة';
  END IF;

  v_parent_branch_id:=NULLIF(p_branch_data->>'parent_branch_id','')::uuid;
  IF v_parent_branch_id IS NOT NULL
     AND NOT v_is_company_manager
     AND NOT private.can_access_branch(p_company_id,v_parent_branch_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='الفرع الأب خارج نطاق وصول المستخدم';
  END IF;

  INSERT INTO public.company_branches(
    company_id,code,name,name_ar,address,city,phone,email,manager_name,
    is_headquarters,is_active,parent_branch_id,branch_type,currency_code,
    timezone,region_code,settings,printer_ip,cash_drawer_ip,invoice_prefix,
    last_invoice_number,cost_center_code,tax_number,tax_region_id,serial_number,
    created_at,updated_at
  ) VALUES (
    p_company_id,v_code,v_name,NULLIF(p_branch_data->>'name_ar',''),
    NULLIF(p_branch_data->>'address',''),NULLIF(p_branch_data->>'city',''),
    NULLIF(p_branch_data->>'phone',''),NULLIF(p_branch_data->>'email',''),
    NULLIF(p_branch_data->>'manager_name',''),v_is_headquarters,
    COALESCE((p_branch_data->>'is_active')::boolean,true),v_parent_branch_id,
    NULLIF(p_branch_data->>'branch_type',''),NULLIF(p_branch_data->>'currency_code',''),
    NULLIF(p_branch_data->>'timezone',''),NULLIF(p_branch_data->>'region_code',''),
    COALESCE(NULLIF(p_branch_data->'settings','null'::jsonb),'{}'::jsonb),
    NULLIF(p_branch_data->>'printer_ip',''),NULLIF(p_branch_data->>'cash_drawer_ip',''),
    NULLIF(p_branch_data->>'invoice_prefix',''),
    COALESCE(NULLIF(p_branch_data->>'last_invoice_number','')::integer,0),
    NULLIF(p_branch_data->>'cost_center_code',''),
    NULLIF(p_branch_data->>'tax_number',''),
    NULLIF(p_branch_data->>'tax_region_id','')::uuid,
    NULLIF(p_branch_data->>'serial_number','')::integer,now(),now()
  )
  RETURNING id INTO v_branch_id;

  -- A branch creator with branch-scoped authority receives access to the
  -- branch they just created, without gaining access to other branches.
  IF NOT v_is_company_manager THEN
    SELECT NOT EXISTS (
      SELECT 1 FROM public.user_branches ub
      WHERE ub.user_id=v_actor_id AND ub.company_id=p_company_id
        AND COALESCE(ub.is_default,false)
    ) INTO v_make_default;

    INSERT INTO public.user_branches(
      user_id,branch_id,company_id,is_default,access_level,assigned_by,created_at,updated_at
    ) VALUES (
      v_actor_id,v_branch_id,p_company_id,v_make_default,'write',v_actor_id,now(),now()
    )
    ON CONFLICT (user_id,branch_id) DO NOTHING;

    IF v_make_default THEN
      UPDATE public.user_profiles
      SET current_branch_id=COALESCE(current_branch_id,v_branch_id),
          updated_at=now()
      WHERE id=v_actor_id AND company_id=p_company_id;
    END IF;
  END IF;

  RETURN v_branch_id;
END;
$create_branch$;

REVOKE ALL ON FUNCTION public.create_company_branch_v1(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.create_company_branch_v1(uuid,jsonb) TO authenticated;
REVOKE INSERT ON TABLE public.company_branches FROM PUBLIC,anon,authenticated;
