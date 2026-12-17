-- Talangin PostgreSQL Schema, RLS Policies, and Atomic RPCs
-- Aligned with Blueprint Talangin v1.0 (Sections 06, 08, 09, 10)

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ---------------------------------------------------------------------------
-- 1. TABLES
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY,
  username TEXT NOT NULL,
  display_name TEXT NOT NULL,
  avatar_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT profiles_username_format CHECK (username ~ '^[a-z0-9_]{3,24}$'),
  CONSTRAINT profiles_display_name_nonempty CHECK (char_length(trim(display_name)) >= 1)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_lower
  ON public.profiles (lower(username));

CREATE TABLE IF NOT EXISTS public.groups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  currency TEXT NOT NULL DEFAULT 'IDR',
  invite_code TEXT NOT NULL UNIQUE,
  invite_code_expires_at TIMESTAMPTZ,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  version INTEGER NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT groups_name_nonempty CHECK (char_length(trim(name)) >= 1),
  CONSTRAINT groups_currency_len CHECK (char_length(currency) = 3)
);

CREATE INDEX IF NOT EXISTS idx_groups_created_by ON public.groups(created_by);
CREATE INDEX IF NOT EXISTS idx_groups_invite_code ON public.groups(invite_code);

CREATE TABLE IF NOT EXISTS public.group_members (
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL DEFAULT 'member',
  status TEXT NOT NULL DEFAULT 'pending',
  joined_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, user_id),
  CONSTRAINT group_members_role_check CHECK (role IN ('admin', 'member')),
  CONSTRAINT group_members_status_check CHECK (
    status IN ('pending', 'accepted', 'declined', 'removed', 'archived')
  )
);

CREATE INDEX IF NOT EXISTS idx_group_members_user_status
  ON public.group_members(user_id, status);

CREATE TABLE IF NOT EXISTS public.group_invitations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  invited_user_id UUID REFERENCES public.profiles(id) ON DELETE CASCADE,
  invited_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  method TEXT NOT NULL DEFAULT 'username',
  status TEXT NOT NULL DEFAULT 'pending',
  expires_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT group_invitations_method_check CHECK (method IN ('username', 'code')),
  CONSTRAINT group_invitations_status_check CHECK (
    status IN ('pending', 'accepted', 'declined', 'expired', 'cancelled')
  )
);

CREATE INDEX IF NOT EXISTS idx_group_invitations_invited_user
  ON public.group_invitations(invited_user_id, status);
CREATE INDEX IF NOT EXISTS idx_group_invitations_group
  ON public.group_invitations(group_id, status);

CREATE TABLE IF NOT EXISTS public.expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  amount BIGINT NOT NULL,
  paid_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  split_method TEXT NOT NULL DEFAULT 'equal',
  date TIMESTAMPTZ NOT NULL,
  note TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  is_deleted BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT expenses_title_nonempty CHECK (char_length(trim(title)) >= 1),
  CONSTRAINT expenses_amount_positive CHECK (amount > 0),
  CONSTRAINT expenses_split_method_check CHECK (split_method IN ('equal', 'custom'))
);

CREATE INDEX IF NOT EXISTS idx_expenses_group_date
  ON public.expenses(group_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_expenses_paid_by
  ON public.expenses(paid_by);

CREATE TABLE IF NOT EXISTS public.expense_shares (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  expense_id UUID NOT NULL REFERENCES public.expenses(id) ON DELETE CASCADE,
  member_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  share_amount BIGINT NOT NULL,
  CONSTRAINT expense_shares_amount_nonneg CHECK (share_amount >= 0),
  CONSTRAINT expense_shares_unique_member UNIQUE (expense_id, member_id)
);

CREATE INDEX IF NOT EXISTS idx_expense_shares_expense
  ON public.expense_shares(expense_id);
CREATE INDEX IF NOT EXISTS idx_expense_shares_member
  ON public.expense_shares(member_id);

CREATE TABLE IF NOT EXISTS public.settlements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id UUID NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  from_member UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  to_member UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  amount BIGINT NOT NULL,
  paid_amount BIGINT NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'unpaid',
  note TEXT,
  created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
  paid_at TIMESTAMPTZ,
  version INTEGER NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT settlements_distinct_members CHECK (from_member <> to_member),
  CONSTRAINT settlements_amount_positive CHECK (amount > 0),
  CONSTRAINT settlements_paid_range CHECK (paid_amount >= 0 AND paid_amount <= amount),
  CONSTRAINT settlements_status_check CHECK (
    status IN ('unpaid', 'partial', 'completed', 'cancelled')
  )
);

CREATE INDEX IF NOT EXISTS idx_settlements_group
  ON public.settlements(group_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- 2. AUTH & SECURITY HELPER FUNCTIONS
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.is_accepted_group_member(p_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members gm
    WHERE gm.group_id = p_group_id
      AND gm.user_id = auth.uid()
      AND gm.status = 'accepted'
  );
$$;

CREATE OR REPLACE FUNCTION public.is_group_admin(p_group_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.group_members gm
    WHERE gm.group_id = p_group_id
      AND gm.user_id = auth.uid()
      AND gm.role = 'admin'
      AND gm.status = 'accepted'
  );
$$;

-- Trigger to auto-create profile row from auth metadata on sign up
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_username TEXT;
  v_display TEXT;
BEGIN
  v_username := lower(coalesce(
    nullif(trim(NEW.raw_user_meta_data->>'username'), ''),
    'user_' || substr(replace(NEW.id::text, '-', ''), 1, 10)
  ));
  v_display := coalesce(
    nullif(trim(NEW.raw_user_meta_data->>'display_name'), ''),
    v_username
  );

  INSERT INTO public.profiles (id, username, display_name, avatar_url)
  VALUES (
    NEW.id,
    v_username,
    v_display,
    NEW.raw_user_meta_data->>'avatar_url'
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

-- ---------------------------------------------------------------------------
-- 3. ROW LEVEL SECURITY (RLS)
-- ---------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.group_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_shares ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settlements ENABLE ROW LEVEL SECURITY;

-- PROFILES: Authenticated users can view public profile fields (no email column exists)
CREATE POLICY "profiles_select_authenticated"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (true);

CREATE POLICY "profiles_insert_self"
  ON public.profiles FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = id);

CREATE POLICY "profiles_update_self"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- GROUPS: Only accepted members can read; only admins can update/delete
CREATE POLICY "groups_select_accepted_member"
  ON public.groups FOR SELECT
  TO authenticated
  USING (public.is_accepted_group_member(id));

CREATE POLICY "groups_insert_creator"
  ON public.groups FOR INSERT
  TO authenticated
  WITH CHECK (created_by = auth.uid());

CREATE POLICY "groups_update_admin"
  ON public.groups FOR UPDATE
  TO authenticated
  USING (public.is_group_admin(id))
  WITH CHECK (public.is_group_admin(id));

CREATE POLICY "groups_delete_admin"
  ON public.groups FOR DELETE
  TO authenticated
  USING (public.is_group_admin(id));

-- GROUP MEMBERS: Accepted members see roster; users see own membership/requests
CREATE POLICY "group_members_select"
  ON public.group_members FOR SELECT
  TO authenticated
  USING (public.is_accepted_group_member(group_id) OR user_id = auth.uid());

CREATE POLICY "group_members_insert_admin"
  ON public.group_members FOR INSERT
  TO authenticated
  WITH CHECK (public.is_group_admin(group_id));

CREATE POLICY "group_members_update_admin"
  ON public.group_members FOR UPDATE
  TO authenticated
  USING (public.is_group_admin(group_id))
  WITH CHECK (public.is_group_admin(group_id));

CREATE POLICY "group_members_delete_admin"
  ON public.group_members FOR DELETE
  TO authenticated
  USING (public.is_group_admin(group_id));

-- GROUP INVITATIONS: Invited user or group admin can view
CREATE POLICY "group_invitations_select"
  ON public.group_invitations FOR SELECT
  TO authenticated
  USING (invited_user_id = auth.uid() OR public.is_group_admin(group_id));

CREATE POLICY "group_invitations_insert_admin"
  ON public.group_invitations FOR INSERT
  TO authenticated
  WITH CHECK (public.is_group_admin(group_id) AND invited_by = auth.uid());

CREATE POLICY "group_invitations_update_recipient_or_admin"
  ON public.group_invitations FOR UPDATE
  TO authenticated
  USING (invited_user_id = auth.uid() OR public.is_group_admin(group_id))
  WITH CHECK (invited_user_id = auth.uid() OR public.is_group_admin(group_id));

-- EXPENSES: Accepted members can read & insert; creator or admin can update/delete
CREATE POLICY "expenses_select_accepted_member"
  ON public.expenses FOR SELECT
  TO authenticated
  USING (public.is_accepted_group_member(group_id));

CREATE POLICY "expenses_insert_accepted_member"
  ON public.expenses FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_accepted_group_member(group_id)
    AND created_by = auth.uid()
  );

CREATE POLICY "expenses_update_owner_or_admin"
  ON public.expenses FOR UPDATE
  TO authenticated
  USING (
    public.is_accepted_group_member(group_id)
    AND (created_by = auth.uid() OR public.is_group_admin(group_id))
  )
  WITH CHECK (
    public.is_accepted_group_member(group_id)
    AND (created_by = auth.uid() OR public.is_group_admin(group_id))
  );

CREATE POLICY "expenses_delete_owner_or_admin"
  ON public.expenses FOR DELETE
  TO authenticated
  USING (
    public.is_accepted_group_member(group_id)
    AND (created_by = auth.uid() OR public.is_group_admin(group_id))
  );

-- EXPENSE SHARES: Inherit group membership and ownership/admin rules via parent expense
CREATE POLICY "expense_shares_select_accepted_member"
  ON public.expense_shares FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.expenses e
      WHERE e.id = expense_id
        AND public.is_accepted_group_member(e.group_id)
    )
  );

CREATE POLICY "expense_shares_write_owner_or_admin"
  ON public.expense_shares FOR ALL
  TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.expenses e
      WHERE e.id = expense_id
        AND public.is_accepted_group_member(e.group_id)
        AND (e.created_by = auth.uid() OR public.is_group_admin(e.group_id))
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.expenses e
      WHERE e.id = expense_id
        AND public.is_accepted_group_member(e.group_id)
        AND (e.created_by = auth.uid() OR public.is_group_admin(e.group_id))
    )
  );

-- SETTLEMENTS: Accepted members can read/create/update settlement tracking
CREATE POLICY "settlements_select_accepted_member"
  ON public.settlements FOR SELECT
  TO authenticated
  USING (public.is_accepted_group_member(group_id));

CREATE POLICY "settlements_insert_accepted_member"
  ON public.settlements FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_accepted_group_member(group_id)
    AND created_by = auth.uid()
  );

CREATE POLICY "settlements_update_involved_or_admin"
  ON public.settlements FOR UPDATE
  TO authenticated
  USING (
    public.is_accepted_group_member(group_id)
    AND (
      created_by = auth.uid()
      OR from_member = auth.uid()
      OR to_member = auth.uid()
      OR public.is_group_admin(group_id)
    )
  )
  WITH CHECK (
    public.is_accepted_group_member(group_id)
    AND (
      created_by = auth.uid()
      OR from_member = auth.uid()
      OR to_member = auth.uid()
      OR public.is_group_admin(group_id)
    )
  );

-- ---------------------------------------------------------------------------
-- 4. ATOMIC SERVER-SIDE RPCS
-- ---------------------------------------------------------------------------

-- Safe username search (case-insensitive, never leaks email)
CREATE OR REPLACE FUNCTION public.search_profiles_by_username(p_query TEXT)
RETURNS TABLE (
  id UUID,
  username TEXT,
  display_name TEXT,
  avatar_url TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p.id, p.username, p.display_name, p.avatar_url
  FROM public.profiles p
  WHERE lower(p.username) LIKE lower(trim(leading '@' from p_query)) || '%'
    AND p.id <> auth.uid()
  ORDER BY lower(p.username) ASC
  LIMIT 20;
$$;

CREATE OR REPLACE FUNCTION public.is_username_available(p_username TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE lower(username) = lower(trim(leading '@' from p_username))
  );
$$;

-- Create group and register creator as accepted admin atomically
CREATE OR REPLACE FUNCTION public.create_group_with_admin(
  p_id UUID,
  p_name TEXT,
  p_currency TEXT DEFAULT 'IDR',
  p_invite_code TEXT DEFAULT NULL
)
RETURNS public.groups
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_group public.groups;
  v_code TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: Sign in required';
  END IF;

  v_code := coalesce(
    nullif(trim(p_invite_code), ''),
    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
  );

  INSERT INTO public.groups (id, name, currency, invite_code, invite_code_expires_at, created_by)
  VALUES (
    coalesce(p_id, gen_random_uuid()),
    trim(p_name),
    upper(coalesce(nullif(trim(p_currency), ''), 'IDR')),
    v_code,
    now() + interval '14 days',
    auth.uid()
  )
  RETURNING * INTO v_group;

  INSERT INTO public.group_members (group_id, user_id, role, status, joined_at)
  VALUES (v_group.id, auth.uid(), 'admin', 'accepted', now());

  RETURN v_group;
END;
$$;

-- Atomic expense + expense_shares creation
CREATE OR REPLACE FUNCTION public.create_expense_atomic(
  p_id UUID,
  p_group_id UUID,
  p_title TEXT,
  p_amount BIGINT,
  p_paid_by UUID,
  p_split_method TEXT,
  p_date TIMESTAMPTZ,
  p_note TEXT,
  p_shares JSONB
)
RETURNS public.expenses
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_expense public.expenses;
  v_sum BIGINT;
  v_item JSONB;
  v_member_id UUID;
  v_share_amount BIGINT;
BEGIN
  IF NOT public.is_accepted_group_member(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only accepted group members can add expenses';
  END IF;

  IF p_amount <= 0 THEN
    RAISE EXCEPTION 'VALIDATION: Expense amount must be positive';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = p_group_id AND user_id = p_paid_by AND status IN ('accepted', 'archived')
  ) THEN
    RAISE EXCEPTION 'VALIDATION: Payer must belong to the group';
  END IF;

  SELECT coalesce(sum((elem->>'share_amount')::BIGINT), 0)
  INTO v_sum
  FROM jsonb_array_elements(p_shares) AS elem;

  IF v_sum <> p_amount THEN
    RAISE EXCEPTION 'VALIDATION: Sum of shares (%) must equal amount (%)', v_sum, p_amount;
  END IF;

  INSERT INTO public.expenses (
    id, group_id, title, amount, paid_by, created_by, split_method, date, note
  )
  VALUES (
    coalesce(p_id, gen_random_uuid()),
    p_group_id,
    trim(p_title),
    p_amount,
    p_paid_by,
    auth.uid(),
    p_split_method,
    p_date,
    nullif(trim(p_note), '')
  )
  RETURNING * INTO v_expense;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_shares) LOOP
    v_member_id := (v_item->>'member_id')::UUID;
    v_share_amount := (v_item->>'share_amount')::BIGINT;

    IF v_share_amount < 0 THEN
      RAISE EXCEPTION 'VALIDATION: Share amount cannot be negative';
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.group_members
      WHERE group_id = p_group_id AND user_id = v_member_id AND status IN ('accepted', 'archived')
    ) THEN
      RAISE EXCEPTION 'VALIDATION: Share member % does not belong to group', v_member_id;
    END IF;

    INSERT INTO public.expense_shares (id, expense_id, member_id, share_amount)
    VALUES (
      coalesce((v_item->>'id')::UUID, gen_random_uuid()),
      v_expense.id,
      v_member_id,
      v_share_amount
    );
  END LOOP;

  RETURN v_expense;
END;
$$;

-- Atomic versioned expense update (prevents silent overwrite on concurrent edit)
CREATE OR REPLACE FUNCTION public.update_expense_atomic(
  p_expense_id UUID,
  p_expected_version INTEGER,
  p_title TEXT,
  p_amount BIGINT,
  p_paid_by UUID,
  p_split_method TEXT,
  p_date TIMESTAMPTZ,
  p_note TEXT,
  p_shares JSONB
)
RETURNS public.expenses
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_existing public.expenses;
  v_updated public.expenses;
  v_sum BIGINT;
  v_item JSONB;
BEGIN
  SELECT * INTO v_existing
  FROM public.expenses
  WHERE id = p_expense_id
  FOR UPDATE;

  IF NOT FOUND OR v_existing.is_deleted THEN
    RAISE EXCEPTION 'NOT_FOUND: Expense does not exist';
  END IF;

  IF NOT public.is_accepted_group_member(v_existing.group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Non-member cannot edit expense';
  END IF;

  IF v_existing.created_by <> auth.uid() AND NOT public.is_group_admin(v_existing.group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only creator or group admin can edit this expense';
  END IF;

  IF v_existing.version <> p_expected_version THEN
    RAISE EXCEPTION 'CONFLICT: Expense was modified by another member (server version %, expected %)',
      v_existing.version, p_expected_version;
  END IF;

  SELECT coalesce(sum((elem->>'share_amount')::BIGINT), 0)
  INTO v_sum
  FROM jsonb_array_elements(p_shares) AS elem;

  IF v_sum <> p_amount THEN
    RAISE EXCEPTION 'VALIDATION: Sum of shares (%) must equal amount (%)', v_sum, p_amount;
  END IF;

  UPDATE public.expenses
  SET title = trim(p_title),
      amount = p_amount,
      paid_by = p_paid_by,
      split_method = p_split_method,
      date = p_date,
      note = nullif(trim(p_note), ''),
      version = version + 1,
      updated_at = now()
  WHERE id = p_expense_id
  RETURNING * INTO v_updated;

  DELETE FROM public.expense_shares WHERE expense_id = p_expense_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_shares) LOOP
    INSERT INTO public.expense_shares (id, expense_id, member_id, share_amount)
    VALUES (
      coalesce((v_item->>'id')::UUID, gen_random_uuid()),
      p_expense_id,
      (v_item->>'member_id')::UUID,
      (v_item->>'share_amount')::BIGINT
    );
  END LOOP;

  RETURN v_updated;
END;
$$;

-- Atomic soft delete with RBAC + version check
CREATE OR REPLACE FUNCTION public.soft_delete_expense_atomic(
  p_expense_id UUID,
  p_expected_version INTEGER
)
RETURNS public.expenses
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_existing public.expenses;
  v_deleted public.expenses;
BEGIN
  SELECT * INTO v_existing FROM public.expenses WHERE id = p_expense_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Expense not found';
  END IF;

  IF v_existing.created_by <> auth.uid() AND NOT public.is_group_admin(v_existing.group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only creator or group admin can delete this expense';
  END IF;

  IF v_existing.version <> p_expected_version THEN
    RAISE EXCEPTION 'CONFLICT: Expense changed on server';
  END IF;

  UPDATE public.expenses
  SET is_deleted = true,
      version = version + 1,
      updated_at = now()
  WHERE id = p_expense_id
  RETURNING * INTO v_deleted;

  RETURN v_deleted;
END;
$$;

-- Send direct username invitation (admin only)
CREATE OR REPLACE FUNCTION public.invite_member_by_username(
  p_group_id UUID,
  p_username TEXT
)
RETURNS public.group_invitations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_target_user UUID;
  v_inv public.group_invitations;
BEGIN
  IF NOT public.is_group_admin(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only group admin can invite members';
  END IF;

  SELECT id INTO v_target_user
  FROM public.profiles
  WHERE lower(username) = lower(trim(leading '@' from p_username));

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Username not found';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = p_group_id AND user_id = v_target_user AND status = 'accepted'
  ) THEN
    RAISE EXCEPTION 'VALIDATION: User is already an accepted member';
  END IF;

  INSERT INTO public.group_members (group_id, user_id, role, status, updated_at)
  VALUES (p_group_id, v_target_user, 'member', 'pending', now())
  ON CONFLICT (group_id, user_id) DO UPDATE
    SET status = 'pending', updated_at = now();

  INSERT INTO public.group_invitations (
    group_id, invited_user_id, invited_by, method, status, expires_at
  )
  VALUES (
    p_group_id, v_target_user, auth.uid(), 'username', 'pending', now() + interval '7 days'
  )
  RETURNING * INTO v_inv;

  RETURN v_inv;
END;
$$;

-- Recipient responds to invitation (with expiry validation)
CREATE OR REPLACE FUNCTION public.respond_to_invitation_atomic(
  p_invitation_id UUID,
  p_accept BOOLEAN
)
RETURNS public.group_invitations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_inv public.group_invitations;
  v_new_status TEXT;
BEGIN
  SELECT * INTO v_inv
  FROM public.group_invitations
  WHERE id = p_invitation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Invitation not found';
  END IF;

  IF v_inv.invited_user_id <> auth.uid() THEN
    RAISE EXCEPTION 'FORBIDDEN: Invitation belongs to another user';
  END IF;

  IF v_inv.status <> 'pending' THEN
    RAISE EXCEPTION 'VALIDATION: Invitation is already %', v_inv.status;
  END IF;

  IF v_inv.expires_at IS NOT NULL AND v_inv.expires_at < now() THEN
    UPDATE public.group_invitations
    SET status = 'expired', updated_at = now()
    WHERE id = p_invitation_id;
    RAISE EXCEPTION 'EXPIRED: Invitation has expired';
  END IF;

  v_new_status := CASE WHEN p_accept THEN 'accepted' ELSE 'declined' END;

  UPDATE public.group_invitations
  SET status = v_new_status, updated_at = now()
  WHERE id = p_invitation_id
  RETURNING * INTO v_inv;

  INSERT INTO public.group_members (group_id, user_id, role, status, joined_at, updated_at)
  VALUES (
    v_inv.group_id,
    auth.uid(),
    'member',
    v_new_status,
    CASE WHEN p_accept THEN now() ELSE NULL END,
    now()
  )
  ON CONFLICT (group_id, user_id) DO UPDATE
    SET status = v_new_status,
        joined_at = CASE WHEN p_accept THEN now() ELSE public.group_members.joined_at END,
        updated_at = now();

  RETURN v_inv;
END;
$$;

-- Request to join group using invite code/link (awaits admin approval)
CREATE OR REPLACE FUNCTION public.request_join_by_code_atomic(p_invite_code TEXT)
RETURNS public.group_invitations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_group public.groups;
  v_inv public.group_invitations;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED: Sign in required';
  END IF;

  SELECT * INTO v_group
  FROM public.groups
  WHERE upper(invite_code) = upper(trim(p_invite_code));

  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_FOUND: Invite code not found';
  END IF;

  IF v_group.invite_code_expires_at IS NOT NULL AND v_group.invite_code_expires_at < now() THEN
    RAISE EXCEPTION 'EXPIRED: Invite code has expired';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = v_group.id AND user_id = auth.uid() AND status = 'accepted'
  ) THEN
    RAISE EXCEPTION 'VALIDATION: You are already a member of this group';
  END IF;

  INSERT INTO public.group_members (group_id, user_id, role, status, updated_at)
  VALUES (v_group.id, auth.uid(), 'member', 'pending', now())
  ON CONFLICT (group_id, user_id) DO UPDATE
    SET status = 'pending', updated_at = now();

  INSERT INTO public.group_invitations (
    group_id, invited_user_id, invited_by, method, status, expires_at
  )
  VALUES (
    v_group.id, auth.uid(), auth.uid(), 'code', 'pending', v_group.invite_code_expires_at
  )
  RETURNING * INTO v_inv;

  RETURN v_inv;
END;
$$;

-- Admin approves or declines a join request
CREATE OR REPLACE FUNCTION public.review_member_request_atomic(
  p_group_id UUID,
  p_user_id UUID,
  p_approve BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_status TEXT := CASE WHEN p_approve THEN 'accepted' ELSE 'declined' END;
BEGIN
  IF NOT public.is_group_admin(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only group admin can approve requests';
  END IF;

  UPDATE public.group_members
  SET status = v_status,
      joined_at = CASE WHEN p_approve THEN now() ELSE joined_at END,
      updated_at = now()
  WHERE group_id = p_group_id AND user_id = p_user_id;

  UPDATE public.group_invitations
  SET status = v_status, updated_at = now()
  WHERE group_id = p_group_id
    AND invited_user_id = p_user_id
    AND status = 'pending';
END;
$$;

-- Remove member only if no linked expenses/settlements; otherwise archive or reassign
CREATE OR REPLACE FUNCTION public.remove_or_archive_member_atomic(
  p_group_id UUID,
  p_target_user_id UUID,
  p_archive BOOLEAN DEFAULT false,
  p_replacement_user_id UUID DEFAULT NULL
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_has_tx BOOLEAN;
BEGIN
  IF NOT public.is_group_admin(p_group_id) THEN
    RAISE EXCEPTION 'FORBIDDEN: Only group admin can manage members';
  END IF;

  IF p_target_user_id = auth.uid() THEN
    RAISE EXCEPTION 'VALIDATION: Admin cannot remove themselves directly';
  END IF;

  SELECT (
    EXISTS (
      SELECT 1 FROM public.expenses e
      WHERE e.group_id = p_group_id AND NOT e.is_deleted
        AND (e.paid_by = p_target_user_id OR EXISTS (
          SELECT 1 FROM public.expense_shares es
          WHERE es.expense_id = e.id AND es.member_id = p_target_user_id
        ))
    )
    OR EXISTS (
      SELECT 1 FROM public.settlements s
      WHERE s.group_id = p_group_id
        AND s.status <> 'cancelled'
        AND (s.from_member = p_target_user_id OR s.to_member = p_target_user_id)
    )
  ) INTO v_has_tx;

  IF p_replacement_user_id IS NOT NULL THEN
    IF p_replacement_user_id = p_target_user_id THEN
      RAISE EXCEPTION 'VALIDATION: Replacement must be a different accepted member';
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.group_members
      WHERE group_id = p_group_id AND user_id = p_replacement_user_id AND status = 'accepted'
    ) THEN
      RAISE EXCEPTION 'VALIDATION: Replacement member is not active in this group';
    END IF;

    UPDATE public.expenses
    SET paid_by = p_replacement_user_id, version = version + 1, updated_at = now()
    WHERE group_id = p_group_id AND paid_by = p_target_user_id;

    -- Merge shares if replacement already participates in the same expense, then reassign
    UPDATE public.expense_shares target
    SET share_amount = target.share_amount + src.share_amount
    FROM public.expense_shares src
    JOIN public.expenses e ON e.id = src.expense_id
    WHERE e.group_id = p_group_id
      AND src.member_id = p_target_user_id
      AND target.expense_id = src.expense_id
      AND target.member_id = p_replacement_user_id;

    DELETE FROM public.expense_shares src
    USING public.expenses e, public.expense_shares existing
    WHERE e.id = src.expense_id
      AND e.group_id = p_group_id
      AND src.member_id = p_target_user_id
      AND existing.expense_id = src.expense_id
      AND existing.member_id = p_replacement_user_id;

    UPDATE public.expense_shares
    SET member_id = p_replacement_user_id
    WHERE member_id = p_target_user_id
      AND expense_id IN (SELECT id FROM public.expenses WHERE group_id = p_group_id);

    UPDATE public.settlements
    SET from_member = p_replacement_user_id, version = version + 1, updated_at = now()
    WHERE group_id = p_group_id AND from_member = p_target_user_id;

    UPDATE public.settlements
    SET to_member = p_replacement_user_id, version = version + 1, updated_at = now()
    WHERE group_id = p_group_id AND to_member = p_target_user_id;

    UPDATE public.group_members
    SET status = 'removed', updated_at = now()
    WHERE group_id = p_group_id AND user_id = p_target_user_id;

    RETURN 'replaced';
  END IF;

  IF v_has_tx THEN
    IF NOT p_archive THEN
      RAISE EXCEPTION 'HAS_TRANSACTIONS: Member has linked expenses or settlements. Archive or replace instead.';
    END IF;

    UPDATE public.group_members
    SET status = 'archived', updated_at = now()
    WHERE group_id = p_group_id AND user_id = p_target_user_id;

    RETURN 'archived';
  END IF;

  UPDATE public.group_members
  SET status = 'removed', updated_at = now()
  WHERE group_id = p_group_id AND user_id = p_target_user_id;

  RETURN 'removed';
END;
$$;

-- Return incoming invitations for current user with safe group summary (without opening full group RLS)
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

-- Resolve login email by username internally for username + password sign-in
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

-- Permanently delete current authenticated user account (Auth identity + solo groups;
-- preserves & anonymizes shared ledger entries if active co-members exist so balances stay intact).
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

  -- Remove pending invitations involving this user
  DELETE FROM public.group_invitations
  WHERE invited_user_id = v_uid;

  -- Handle groups where user is creator or member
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
      -- No other accepted members: remove entire solo group atomically
      DELETE FROM public.groups WHERE id = v_grp.id;
    ELSE
      -- Promote another accepted member if no other admin remains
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

-- ---------------------------------------------------------------------------
-- 5. REALTIME PUBLICATION
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE
      public.groups,
      public.group_members,
      public.group_invitations,
      public.expenses,
      public.expense_shares,
      public.settlements;
  END IF;
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;
