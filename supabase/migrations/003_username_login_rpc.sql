-- Incremental patch: enable signing in with @username + password

CREATE OR REPLACE FUNCTION public.resolve_login_email_by_username(p_username TEXT)
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT u.email
  FROM auth.users u
  JOIN public.profiles p ON p.id = u.id
  WHERE lower(p.username) = lower(trim(leading '@' from p_username))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.resolve_login_email_by_username(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.resolve_login_email_by_username(TEXT) TO anon, authenticated;

