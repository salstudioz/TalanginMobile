-- Incremental patch for existing Talangin Supabase deployments:
-- Adds get_my_incoming_invitations() so invitees can see group names safely before accepting.

CREATE OR REPLACE FUNCTION public.get_my_incoming_invitations()
RETURNS TABLE (
  id UUID,
  group_id UUID,
  group_name TEXT,
  group_currency TEXT,
  group_created_by UUID,
  invited_user_id UUID,
  invited_by UUID,
  invited_by_username TEXT,
  invited_by_display_name TEXT,
  method TEXT,
  status TEXT,
  expires_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    gi.id,
    gi.group_id,
    g.name AS group_name,
    g.currency AS group_currency,
    g.created_by AS group_created_by,
    gi.invited_user_id,
    gi.invited_by,
    inviter.username AS invited_by_username,
    inviter.display_name AS invited_by_display_name,
    gi.method,
    gi.status,
    gi.expires_at,
    gi.created_at,
    gi.updated_at
  FROM public.group_invitations gi
  JOIN public.groups g ON g.id = gi.group_id
  LEFT JOIN public.profiles inviter ON inviter.id = gi.invited_by
  WHERE gi.invited_user_id = auth.uid()
  ORDER BY gi.created_at DESC;
$$;

