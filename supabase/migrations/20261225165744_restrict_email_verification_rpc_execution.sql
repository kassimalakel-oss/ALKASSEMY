REVOKE ALL ON FUNCTION public.verify_email_otp(uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.verify_email_otp(uuid, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.verify_email_otp(uuid, text) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.resend_verification_code(uuid, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.resend_verification_code(uuid, text, text) FROM anon;
GRANT EXECUTE ON FUNCTION public.resend_verification_code(uuid, text, text) TO authenticated, service_role;
