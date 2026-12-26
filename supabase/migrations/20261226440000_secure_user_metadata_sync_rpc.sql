-- Derive JWT metadata from authoritative tenant tables; never trust client role/permission input.
CREATE OR REPLACE FUNCTION public.get_user_metadata_sync_payload_v1(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $metadata_sync$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_company_id uuid;
  v_target public.user_profiles%rowtype;
  v_role_name text := 'user';
  v_permissions jsonb := '[]'::jsonb;
BEGIN
  IF v_actor_id IS NULL OR p_user_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Authenticated caller and target user are required';
  END IF;

  SELECT up.company_id INTO v_actor_company_id
  FROM public.user_profiles up
  WHERE up.id=v_actor_id AND COALESCE(up.is_active,false);

  IF NOT private.is_platform_admin() THEN
    IF v_actor_company_id IS NULL THEN
      RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Active company manager is required';
    END IF;
    IF NOT (
      private.has_company_permission(v_actor_company_id,'settings','manage_users')
      OR private.has_company_permission(v_actor_company_id,'users','update')
      OR private.has_company_permission(v_actor_company_id,'settings','manage_roles')
      OR private.has_company_permission(v_actor_company_id,'roles','update')
    ) THEN
      RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Permission to synchronize user role metadata is required';
    END IF;
  END IF;

  SELECT * INTO v_target
  FROM public.user_profiles up
  WHERE up.id=p_user_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Target user profile does not exist';
  END IF;

  IF EXISTS (SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=p_user_id)
     AND NOT private.is_platform_admin() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Platform identity metadata is protected';
  END IF;

  IF NOT private.is_platform_admin()
     AND (v_target.company_id IS DISTINCT FROM v_actor_company_id) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Target user belongs to another company';
  END IF;

  IF EXISTS (SELECT 1 FROM private.platform_admins pa WHERE pa.user_id=p_user_id) THEN
    RETURN jsonb_build_object(
      'user_id',p_user_id,'role','admin','permissions','[]'::jsonb
    );
  END IF;

  IF COALESCE(v_target.is_active,false) AND v_target.company_id IS NOT NULL
     AND v_target.role_id IS NOT NULL THEN
    SELECT r.name INTO v_role_name
    FROM public.roles r
    WHERE r.id=v_target.role_id
      AND r.company_id=v_target.company_id
      AND COALESCE(r.is_active,false)
      AND NOT COALESCE(r.is_super_admin,false);

    IF FOUND THEN
      SELECT COALESCE(
        jsonb_agg(permission_name ORDER BY permission_name),
        '[]'::jsonb
      ) INTO v_permissions
      FROM (
        SELECT DISTINCT p.name AS permission_name
        FROM public.role_permissions rp
        JOIN public.permissions p ON p.id=rp.permission_id
        WHERE rp.role_id=v_target.role_id
          AND COALESCE(p.is_active,false)
          AND p.name<>'system.owner'
      ) active_permissions;
    ELSE
      v_role_name:='user';
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'user_id',p_user_id,
    'role',v_role_name,
    'permissions',v_permissions
  );
END;
$metadata_sync$;

REVOKE ALL ON FUNCTION public.get_user_metadata_sync_payload_v1(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_user_metadata_sync_payload_v1(uuid) TO authenticated;
