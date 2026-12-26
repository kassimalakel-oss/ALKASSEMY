CREATE OR REPLACE FUNCTION public.get_email_verification_status(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $function$
DECLARE
  v_created_at timestamptz;
  v_expires_at timestamptz;
BEGIN
  IF auth.uid() IS DISTINCT FROM p_user_id THEN
    RETURN jsonb_build_object('hasPendingVerification', false);
  END IF;

  SELECT vc.created_at, vc.expires_at
    INTO v_created_at, v_expires_at
  FROM public.verification_codes AS vc
  WHERE vc.user_id = p_user_id
    AND vc.type = 'email'
    AND vc.used_at IS NULL
  ORDER BY vc.created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('hasPendingVerification', false);
  END IF;

  RETURN jsonb_build_object(
    'hasPendingVerification', true,
    'created_at', v_created_at,
    'expires_at', v_expires_at
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_email_verification_status(uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_email_verification_status(uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.get_email_verification_status(uuid) TO authenticated;
