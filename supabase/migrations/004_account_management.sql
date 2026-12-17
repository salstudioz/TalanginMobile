-- Incremental patch: allow account deletion without breaking shared ledger integrity

ALTER TABLE public.profiles DROP CONSTRAINT IF EXISTS profiles_id_fkey;

CREATE OR REPLACE FUNCTION public.delete_my_account_atomic()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_grp RECORD;
  v_next_admin UUID;
  v_has_ledger_refs BOOLEAN;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: Sign in required';
  END IF;

  DELETE FROM public.group_invitations
  WHERE invited_user_id = v_uid;

  FOR v_grp IN
    SELECT DISTINCT g.id, g.created_by
    FROM public.groups g
    LEFT JOIN public.group_members gm ON gm.group_id = g.id AND gm.user_id = v_uid
    WHERE g.created_by = v_uid OR gm.user_id = v_uid
  LOOP
    SELECT gm.user_id INTO v_next_admin
    FROM public.group_members gm
    WHERE gm.group_id = v_grp.id
      AND gm.user_id <> v_uid
      AND gm.status = 'accepted'
    ORDER BY (gm.role = 'admin') DESC, gm.joined_at ASC NULLS LAST
    LIMIT 1;

    IF v_next_admin IS NULL THEN
      DELETE FROM public.groups WHERE id = v_grp.id;
    ELSE
      IF NOT EXISTS (
        SELECT 1 FROM public.group_members
        WHERE group_id = v_grp.id
          AND user_id <> v_uid
          AND role = 'admin'
          AND status = 'accepted'
      ) THEN
        UPDATE public.group_members
        SET role = 'admin', updated_at = now()
        WHERE group_id = v_grp.id AND user_id = v_next_admin;
      END IF;

      IF v_grp.created_by = v_uid THEN
        UPDATE public.groups
        SET created_by = v_next_admin, updated_at = now()
        WHERE id = v_grp.id;
      END IF;

      UPDATE public.group_invitations
      SET invited_by = v_next_admin, updated_at = now()
      WHERE group_id = v_grp.id AND invited_by = v_uid;
    END IF;
  END LOOP;

  SELECT (
    EXISTS (SELECT 1 FROM public.expenses WHERE paid_by = v_uid OR created_by = v_uid)
    OR EXISTS (SELECT 1 FROM public.expense_shares WHERE member_id = v_uid)
    OR EXISTS (SELECT 1 FROM public.settlements WHERE from_member = v_uid OR to_member = v_uid OR created_by = v_uid)
    OR EXISTS (SELECT 1 FROM public.groups WHERE created_by = v_uid)
    OR EXISTS (SELECT 1 FROM public.group_invitations WHERE invited_by = v_uid)
  ) INTO v_has_ledger_refs;

  IF v_has_ledger_refs THEN
    UPDATE public.group_members
    SET status = 'archived', role = 'member', updated_at = now()
    WHERE user_id = v_uid;

    UPDATE public.profiles
    SET username = 'deleted_' || substr(replace(v_uid::text, '-', ''), 1, 10),
        display_name = 'Akun dihapus',
        avatar_url = NULL,
        updated_at = now()
    WHERE id = v_uid;
  ELSE
    DELETE FROM public.group_members WHERE user_id = v_uid;
    DELETE FROM public.profiles WHERE id = v_uid;
  END IF;

  DELETE FROM auth.users WHERE id = v_uid;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account_atomic() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_my_account_atomic() TO authenticated;

