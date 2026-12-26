CREATE OR REPLACE FUNCTION public.verify_email_otp(
  p_user_id uuid,
  p_otp_code text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $function$
DECLARE
  v_code_id uuid;
  v_rows integer;
BEGIN
  IF auth.uid() IS DISTINCT FROM p_user_id THEN
    RETURN false;
  END IF;

  SELECT vc.id
    INTO v_code_id
  FROM public.verification_codes AS vc
  WHERE vc.user_id = p_user_id
    AND vc.code = p_otp_code
    AND vc.type = 'email'
    AND vc.used_at IS NULL
    AND vc.expires_at > now()
  ORDER BY vc.created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF v_code_id IS NULL THEN
    RETURN false;
  END IF;

  UPDATE auth.users
     SET email_confirmed_at = COALESCE(email_confirmed_at, now()),
         confirmed_at = COALESCE(confirmed_at, now())
   WHERE id = p_user_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows = 0 THEN
    RETURN false;
  END IF;

  UPDATE public.user_profiles
     SET is_verified = true,
         updated_at = now()
   WHERE id = p_user_id;

  UPDATE public.verification_codes
     SET used_at = now()
   WHERE id = v_code_id
     AND used_at IS NULL;

  RETURN true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.resend_verification_code(
  p_user_id uuid,
  p_email text,
  p_new_code text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $function$
DECLARE
  v_email text;
BEGIN
  IF auth.uid() IS DISTINCT FROM p_user_id THEN
    RETURN false;
  END IF;

  IF p_new_code IS NULL OR p_new_code !~ '^[0-9]{6}$' THEN
    RETURN false;
  END IF;

  SELECT lower(u.email)
    INTO v_email
  FROM auth.users AS u
  WHERE u.id = p_user_id;

  IF v_email IS NULL OR v_email <> lower(trim(p_email)) THEN
    RETURN false;
  END IF;

  DELETE FROM public.verification_codes
  WHERE user_id = p_user_id
    AND type = 'email'
    AND used_at IS NULL;

  INSERT INTO public.verification_codes (
    user_id, code, type, expires_at
  )
  VALUES (
    p_user_id, p_new_code, 'email', now() + interval '10 minutes'
  );

  RETURN true;
END;
$function$;
