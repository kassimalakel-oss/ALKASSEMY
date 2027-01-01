-- Return only identifiers for metadata refresh after role or user changes.
-- This avoids requiring direct broad user_profiles reads from role managers.
CREATE OR REPLACE FUNCTION public.get_company_user_ids_for_metadata_sync_v1(
  p_company_id uuid,
  p_role_id uuid DEFAULT NULL
) RETURNS uuid[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
SET row_security = off
AS $metadata_users$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_actor_company_id uuid;
  v_ids uuid[];
BEGIN
  IF v_actor_id IS NULL OR p_company_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Authenticated caller and company are required';
  END IF;

  IF NOT private.is_platform_admin() THEN
    SELECT up.company_id INTO v_actor_company_id
    FROM public.user_profiles up
    WHERE up.id=v_actor_id AND COALESCE(up.is_active,false);
    IF NOT FOUND OR v_actor_company_id IS DISTINCT FROM p_company_id THEN
      RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Company scope does not match caller';
    END IF;

    IF p_role_id IS NULL THEN
      IF NOT (
        private.has_company_permission(p_company_id,'settings','manage_users')
        OR private.has_company_permission(p_company_id,'users','view')
        OR private.has_company_permission(p_company_id,'users','update')
      ) THEN
        RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Permission to list company user identifiers is required';
      END IF;
    ELSE
      IF NOT (
        private.has_company_permission(p_company_id,'settings','manage_roles')
        OR private.has_company_permission(p_company_id,'roles','update')
        OR private.has_company_permission(p_company_id,'settings','manage_users')
        OR private.has_company_permission(p_company_id,'users','update')
      ) THEN
        RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Permission to synchronize role members is required';
      END IF;
      IF NOT EXISTS (
        SELECT 1 FROM public.roles r
        WHERE r.id=p_role_id AND r.company_id=p_company_id
      ) THEN
        RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Role does not belong to caller company';
      END IF;
    END IF;
  ELSIF p_role_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.roles r
    WHERE r.id=p_role_id AND r.company_id=p_company_id
  ) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Role does not belong to requested company';
  END IF;

  SELECT COALESCE(array_agg(up.id ORDER BY up.id),ARRAY[]::uuid[])
  INTO v_ids
  FROM public.user_profiles up
  WHERE up.company_id=p_company_id
    AND (p_role_id IS NULL OR up.role_id=p_role_id);

  RETURN v_ids;
END;
$metadata_users$;

REVOKE ALL ON FUNCTION public.get_company_user_ids_for_metadata_sync_v1(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_company_user_ids_for_metadata_sync_v1(uuid,uuid) TO authenticated;
