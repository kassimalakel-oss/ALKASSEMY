-- The manager chooses the accounting base currency on the registration form.
-- Company, company_settings, HQ branch and default cashbox must all be created
-- with that exact currency inside one transaction.

DROP FUNCTION public.create_company_with_owner(text, text, text);

CREATE OR REPLACE FUNCTION public.create_company_with_owner(p_company_name text, p_owner_email text DEFAULT NULL::text, p_owner_full_name text DEFAULT NULL::text, p_base_currency_code text DEFAULT 'YER'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'auth', 'extensions', 'storage', 'private', 'pg_temp'
 SET row_security TO 'off'
AS $function$
DECLARE
    v_caller_id uuid;
    v_user_id uuid;
    v_owner_email_resolved text;
    v_owner_full_name_resolved text;
    v_email_verified boolean;

    v_company_id uuid;
    v_admin_role_id uuid;
    v_permission_count integer;

    v_viewer_role_id uuid;
    v_view_audit_permission_id uuid;

    v_active_permissions integer;
    v_base_currency_id uuid;
    v_base_currency_code text;
BEGIN
    -- =========================================================
    -- 0) Identify caller & Platform Owner
    -- =========================================================
    v_caller_id := auth.uid();
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Authenticated company registration is required';
    END IF;
    IF private.is_platform_admin() THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='The platform account cannot register as a company owner';
    END IF;

    -- =========================================================
    -- 1) Resolve target user
    -- =========================================================
    v_user_id := v_caller_id;

    SELECT email, raw_user_meta_data->>'full_name', email_confirmed_at IS NOT NULL
    INTO v_owner_email_resolved, v_owner_full_name_resolved, v_email_verified
    FROM auth.users
    WHERE id = v_user_id;

    IF NOT FOUND OR v_owner_email_resolved IS NULL OR NOT COALESCE(v_email_verified,false) THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='A verified authenticated email is required to register a company';
    END IF;

    IF p_owner_email IS NOT NULL
       AND lower(btrim(p_owner_email)) <> lower(v_owner_email_resolved) THEN
        RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Owner email must match the authenticated account';
    END IF;

    IF p_owner_full_name IS NOT NULL THEN
        v_owner_full_name_resolved := p_owner_full_name;
    END IF;

    -- =========================================================
    -- 2) Company ownership constraint
    -- =========================================================
    IF EXISTS (
        SELECT 1 FROM public.user_profiles up
        WHERE up.id=v_user_id AND up.company_id IS NOT NULL
    ) THEN
        RAISE EXCEPTION USING ERRCODE='23505',
          MESSAGE='This account already belongs to a company';
    END IF;

    IF EXISTS (SELECT 1 FROM public.companies c WHERE c.owner_id = v_user_id) THEN
        RAISE EXCEPTION 'المستخدم مالك لشركة بالفعل';
    END IF;

    -- Resolve and validate the manager-selected base currency before any
    -- company records are created. The currency row must be active.
    SELECT id, code
    INTO v_base_currency_id, v_base_currency_code
    FROM public.currencies
    WHERE code = upper(btrim(COALESCE(p_base_currency_code, 'YER')))
      AND COALESCE(is_active, true)
    LIMIT 1;

    IF v_base_currency_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023',
          MESSAGE = 'Selected company base currency is invalid or inactive';
    END IF;

    -- =========================================================
    -- 3) Insert company with the selected base currency (same transaction)
    -- =========================================================
    INSERT INTO public.companies (
        name,
        owner_id,
        is_active,
        currency_code
    )
    VALUES (
        TRIM(p_company_name),
        v_user_id,
        true,
        v_base_currency_code
    )
    RETURNING id INTO v_company_id;

    -- =========================================================
    -- 4) Create default entities (HQ/WH/Period/CASH/CC)
    --    MUST happen before inserting/updating user_profiles so
    --    the user_profiles trigger can resolve official codes (B).
    -- =========================================================
    PERFORM public.create_default_company_entities(v_company_id, v_user_id);

    -- Fail the entire registration transaction if any canonical currency
    -- record or the default cashbox diverges from the selected currency.
    IF NOT EXISTS (
        SELECT 1 FROM public.company_settings cs
        WHERE cs.company_id = v_company_id
          AND cs.base_currency_id = v_base_currency_id
          AND cs.base_currency_code = v_base_currency_code
    ) OR NOT EXISTS (
        SELECT 1 FROM public.cash_boxes cb
        WHERE cb.company_id = v_company_id
          AND cb.code = 'CASH-001'
          AND cb.currency_code = v_base_currency_code
          AND cb.company_currency_code = v_base_currency_code
          AND COALESCE(cb.is_deleted, false) = false
    ) OR NOT EXISTS (
        SELECT 1 FROM public.company_branches b
        WHERE b.company_id = v_company_id
          AND b.code = 'HQ-001'
          AND b.currency_code = v_base_currency_code
          AND b.is_headquarters = true
    ) THEN
        RAISE EXCEPTION 'Company defaults were not initialized with selected base currency %', v_base_currency_code;
    END IF;

    -- =========================================================
    -- 5) Ensure Admin role + permissions
    -- =========================================================
    v_admin_role_id := public.ensure_company_admin_role(v_company_id);

    SELECT COUNT(*)
    INTO v_permission_count
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_admin_role_id
      AND COALESCE(p.is_active, true) = true;

    SELECT COUNT(*)
    INTO v_active_permissions
    FROM public.permissions
    WHERE COALESCE(is_active, true) = true
      AND name <> 'system.owner';

    IF v_permission_count = 0 OR v_permission_count <> v_active_permissions THEN
        RAISE EXCEPTION 'Admin role created without permissions for company %, role_id %, got %, expected %',
            v_company_id, v_admin_role_id, v_permission_count, v_active_permissions;
    END IF;

    -- =========================================================
    -- 6) Link user profile as admin
    --    Use UPSERT so we don't create duplicate profiles.
    -- =========================================================
    INSERT INTO public.user_profiles (
        id,
        company_id,
        role,
        user_type,
        role_id,
        is_active,
        updated_at
    )
    VALUES (
        v_user_id,
        v_company_id,
        'admin',
        'admin',
        v_admin_role_id,
        true,
        now()
    )
    ON CONFLICT (id)
    DO UPDATE SET
        company_id = EXCLUDED.company_id,
        role = EXCLUDED.role,
        user_type = EXCLUDED.user_type,
        role_id = EXCLUDED.role_id,
        is_active = EXCLUDED.is_active,
        updated_at = now();

    -- =========================================================
    -- 7) Viewer role + Audit permission
    -- =========================================================
    INSERT INTO public.roles (
        company_id,
        name,
        name_ar,
        description,
        is_system,
        is_active,
        priority
    )
    VALUES (
        v_company_id,
        'Viewer',
        'مشاهد',
        'صلاحيات القراءة فقط',
        true,
        true,
        10
    )
    ON CONFLICT (company_id, name)
    DO NOTHING;

    SELECT id
    INTO v_viewer_role_id
    FROM public.roles
    WHERE company_id = v_company_id
      AND name = 'Viewer'
    LIMIT 1;

    SELECT id
    INTO v_view_audit_permission_id
    FROM public.permissions
    WHERE module = 'settings'
      AND action = 'view_audit_logs'
    LIMIT 1;

    IF v_viewer_role_id IS NULL THEN
        RAISE EXCEPTION 'Viewer role could not be created for company %', v_company_id;
    END IF;

    IF v_view_audit_permission_id IS NULL THEN
        RAISE EXCEPTION 'Audit permission not found (settings.view_audit_logs)';
    END IF;

    INSERT INTO public.role_permissions (role_id, permission_id)
    VALUES (v_viewer_role_id, v_view_audit_permission_id)
    ON CONFLICT (role_id, permission_id)
    DO NOTHING;

    -- =========================================================
    -- 8) Audit log (best effort)
    -- =========================================================
    BEGIN
        INSERT INTO public.audit_logs (
            company_id,table_name,record_id,action,old_data,new_data,
            changed_by,changed_at,data
        ) VALUES (
            v_company_id,'companies',v_company_id::text,'INSERT',NULL,
            jsonb_build_object(
                'company_name',p_company_name,
                'owner_email',v_owner_email_resolved,
                'owner_full_name',v_owner_full_name_resolved,
                'base_currency_code',v_base_currency_code,
                'admin_role_id',v_admin_role_id,
                'viewer_role_id',v_viewer_role_id
            ),
            v_user_id,now(),
            jsonb_build_object('source','create_company_with_owner')
        );
    EXCEPTION WHEN OTHERS THEN
        NULL;
    END;

    RETURN jsonb_build_object(
        'company_id', v_company_id,
        'owner_id', v_user_id,
        'admin_user_id', v_user_id,
        'admin_role_id', v_admin_role_id,
        'user_type', 'admin',
        'role', 'admin',
        'permissions_count', v_permission_count,
        'viewer_role_id', v_viewer_role_id,
        'base_currency_id', v_base_currency_id,
        'base_currency_code', v_base_currency_code
    );
END;
$function$;

ALTER FUNCTION public.create_company_with_owner(text, text, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_company_with_owner(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_company_with_owner(text, text, text, text) TO authenticated, service_role;
