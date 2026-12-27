CREATE TABLE public.campuses (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug = pg_catalog.lower(slug) AND slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(name)) BETWEEN 1 AND 120),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'active', 'inactive')),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

CREATE TABLE public.campus_email_domains (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE CASCADE,
  domain text NOT NULL CHECK (
    domain = pg_catalog.lower(domain)
    AND domain ~ '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$'
  ),
  is_active boolean NOT NULL DEFAULT true,
  is_verified boolean NOT NULL DEFAULT false,
  verified_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT campus_email_domains_verified_timestamp_check
    CHECK (is_verified = (verified_at IS NOT NULL)),
  CONSTRAINT campus_email_domains_campus_domain_unique UNIQUE (campus_id, domain)
);

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  handle text NOT NULL UNIQUE CHECK (
    handle = pg_catalog.lower(handle)
    AND handle ~ '^[a-z0-9_]{3,30}$'
  ),
  display_name text NOT NULL DEFAULT 'Campus member'
    CHECK (pg_catalog.length(pg_catalog.btrim(display_name)) BETWEEN 1 AND 80),
  bio text NOT NULL DEFAULT '' CHECK (pg_catalog.length(bio) <= 500),
  avatar_url text,
  discoverability text NOT NULL DEFAULT 'campus'
    CHECK (discoverability IN ('campus', 'hidden')),
  push_notifications_enabled boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

CREATE TABLE public.campus_memberships (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'active', 'suspended', 'left')),
  role text NOT NULL DEFAULT 'member' CHECK (role IN ('member', 'moderator')),
  joined_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT campus_memberships_campus_user_unique UNIQUE (campus_id, user_id),
  CONSTRAINT campus_memberships_id_campus_unique UNIQUE (id, campus_id),
  CONSTRAINT campus_memberships_status_joined_at_check
    CHECK (status <> 'active' OR joined_at IS NOT NULL)
);

CREATE TABLE public.platform_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  granted_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  granted_by uuid REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE public.posts (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  category text NOT NULL CHECK (category IN ('confessions', 'study', 'events', 'help')),
  course_label text NOT NULL DEFAULT 'Campus Community'
    CHECK (pg_catalog.length(pg_catalog.btrim(course_label)) BETWEEN 1 AND 120),
  title text CHECK (title IS NULL OR pg_catalog.length(pg_catalog.btrim(title)) <= 160),
  body text NOT NULL CHECK (
    pg_catalog.length(pg_catalog.btrim(body)) BETWEEN 1 AND 500
  ),
  is_anonymous boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'published'
    CHECK (status IN ('published', 'hidden', 'removed')),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT posts_id_campus_unique UNIQUE (id, campus_id)
);

CREATE TABLE public.post_authors (
  post_id uuid PRIMARY KEY,
  campus_id uuid NOT NULL,
  author_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT post_authors_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.post_votes (
  campus_id uuid NOT NULL,
  post_id uuid NOT NULL,
  voter_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  vote smallint NOT NULL CHECK (vote IN (-1, 1)),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (post_id, voter_id),
  CONSTRAINT post_votes_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.polls (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  post_id uuid NOT NULL UNIQUE,
  campus_id uuid NOT NULL,
  ends_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT polls_id_campus_unique UNIQUE (id, campus_id),
  CONSTRAINT polls_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.poll_options (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  poll_id uuid NOT NULL,
  campus_id uuid NOT NULL,
  label text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(label)) BETWEEN 1 AND 120),
  position smallint NOT NULL CHECK (position BETWEEN 1 AND 4),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT poll_options_poll_position_unique UNIQUE (poll_id, position),
  CONSTRAINT poll_options_id_poll_campus_unique UNIQUE (id, poll_id, campus_id),
  CONSTRAINT poll_options_poll_campus_fk
    FOREIGN KEY (poll_id, campus_id)
    REFERENCES public.polls(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.poll_votes (
  poll_id uuid NOT NULL,
  campus_id uuid NOT NULL,
  option_id uuid NOT NULL,
  voter_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (poll_id, voter_id),
  CONSTRAINT poll_votes_poll_campus_fk
    FOREIGN KEY (poll_id, campus_id)
    REFERENCES public.polls(id, campus_id) ON DELETE CASCADE,
  CONSTRAINT poll_votes_option_poll_campus_fk
    FOREIGN KEY (option_id, poll_id, campus_id)
    REFERENCES public.poll_options(id, poll_id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.comments (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  post_id uuid NOT NULL,
  campus_id uuid NOT NULL,
  author_id uuid DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
  body text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(body)) BETWEEN 1 AND 5000),
  status text NOT NULL DEFAULT 'published'
    CHECK (status IN ('published', 'hidden', 'removed')),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT comments_id_campus_unique UNIQUE (id, campus_id),
  CONSTRAINT comments_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.follows (
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  follower_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  followee_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (campus_id, follower_id, followee_id),
  CONSTRAINT follows_not_self_check CHECK (follower_id <> followee_id)
);

CREATE TABLE public.conversations (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  kind text NOT NULL CHECK (kind IN ('direct', 'group')),
  created_by uuid DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
  last_message_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT conversations_id_campus_unique UNIQUE (id, campus_id)
);

CREATE TABLE public.conversation_members (
  conversation_id uuid NOT NULL,
  campus_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  joined_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  left_at timestamptz,
  last_read_at timestamptz,
  PRIMARY KEY (conversation_id, user_id),
  CONSTRAINT conversation_members_id_campus_user_unique
    UNIQUE (conversation_id, campus_id, user_id),
  CONSTRAINT conversation_members_conversation_campus_fk
    FOREIGN KEY (conversation_id, campus_id)
    REFERENCES public.conversations(id, campus_id) ON DELETE CASCADE,
  CONSTRAINT conversation_members_campus_user_fk
    FOREIGN KEY (campus_id, user_id)
    REFERENCES public.campus_memberships(campus_id, user_id) ON DELETE CASCADE
);

CREATE TABLE public.messages (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  conversation_id uuid NOT NULL,
  campus_id uuid NOT NULL,
  sender_id uuid DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
  body text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(body)) BETWEEN 1 AND 4000),
  status text NOT NULL DEFAULT 'visible' CHECK (status IN ('visible', 'removed')),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT messages_id_campus_unique UNIQUE (id, campus_id),
  CONSTRAINT messages_conversation_campus_fk
    FOREIGN KEY (conversation_id, campus_id)
    REFERENCES public.conversations(id, campus_id) ON DELETE CASCADE
);

CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  recipient_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  campus_id uuid REFERENCES public.campuses(id) ON DELETE SET NULL,
  actor_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  notification_type text NOT NULL
    CHECK (notification_type IN ('comment', 'follow', 'message', 'campus_alert', 'trending', 'moderation', 'system')),
  title text NOT NULL CHECK (pg_catalog.length(pg_catalog.btrim(title)) BETWEEN 1 AND 160),
  body text NOT NULL DEFAULT '' CHECK (pg_catalog.length(body) <= 1000),
  post_id uuid,
  comment_id uuid,
  conversation_id uuid,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  read_at timestamptz,
  CONSTRAINT notifications_read_at_check CHECK (is_read = (read_at IS NOT NULL)),
  CONSTRAINT notifications_targets_require_campus_check
    CHECK (
      (post_id IS NULL AND comment_id IS NULL AND conversation_id IS NULL)
      OR campus_id IS NOT NULL
    ),
  CONSTRAINT notifications_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE SET NULL (post_id),
  CONSTRAINT notifications_comment_campus_fk
    FOREIGN KEY (comment_id, campus_id)
    REFERENCES public.comments(id, campus_id) ON DELETE SET NULL (comment_id),
  CONSTRAINT notifications_conversation_campus_fk
    FOREIGN KEY (conversation_id, campus_id)
    REFERENCES public.conversations(id, campus_id) ON DELETE SET NULL (conversation_id)
);

CREATE TABLE public.reports (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  reporter_id uuid DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
  post_id uuid,
  comment_id uuid,
  message_id uuid,
  reported_user_id uuid,
  category text NOT NULL CHECK (category IN ('spam', 'harassment', 'hate_speech', 'safety', 'other')),
  details text NOT NULL DEFAULT '' CHECK (pg_catalog.length(details) <= 2000),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'dismissed', 'actioned')),
  reviewer_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  updated_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT reports_exactly_one_target_check
    CHECK (pg_catalog.num_nonnulls(post_id, comment_id, message_id, reported_user_id) = 1),
  CONSTRAINT reports_id_campus_unique UNIQUE (id, campus_id),
  CONSTRAINT reports_review_state_check
    CHECK ((status = 'pending' AND reviewer_id IS NULL AND reviewed_at IS NULL)
      OR (status <> 'pending' AND reviewer_id IS NOT NULL AND reviewed_at IS NOT NULL)),
  CONSTRAINT reports_post_campus_fk
    FOREIGN KEY (post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT reports_comment_campus_fk
    FOREIGN KEY (comment_id, campus_id)
    REFERENCES public.comments(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT reports_message_campus_fk
    FOREIGN KEY (message_id, campus_id)
    REFERENCES public.messages(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT reports_user_campus_fk
    FOREIGN KEY (campus_id, reported_user_id)
    REFERENCES public.campus_memberships(campus_id, user_id) ON DELETE RESTRICT
);

CREATE TABLE public.moderation_actions (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  report_id uuid NOT NULL REFERENCES public.reports(id) ON DELETE RESTRICT,
  moderator_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  action_type text NOT NULL
    CHECK (action_type IN ('view_report_evidence', 'dismiss_report', 'hide_post', 'remove_post', 'remove_comment', 'remove_message', 'warn_member', 'suspend_member')),
  target_post_id uuid,
  target_comment_id uuid,
  target_message_id uuid,
  target_user_id uuid,
  notes text NOT NULL DEFAULT '' CHECK (pg_catalog.length(notes) <= 2000),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT moderation_actions_target_count_check CHECK (
    (action_type = 'dismiss_report' AND pg_catalog.num_nonnulls(target_post_id, target_comment_id, target_message_id, target_user_id) = 0)
    OR
    (action_type <> 'dismiss_report' AND pg_catalog.num_nonnulls(target_post_id, target_comment_id, target_message_id, target_user_id) = 1)
  ),
  CONSTRAINT moderation_actions_report_campus_fk
    FOREIGN KEY (report_id, campus_id)
    REFERENCES public.reports(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT moderation_actions_post_campus_fk
    FOREIGN KEY (target_post_id, campus_id)
    REFERENCES public.posts(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT moderation_actions_comment_campus_fk
    FOREIGN KEY (target_comment_id, campus_id)
    REFERENCES public.comments(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT moderation_actions_message_campus_fk
    FOREIGN KEY (target_message_id, campus_id)
    REFERENCES public.messages(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT moderation_actions_user_campus_fk
    FOREIGN KEY (campus_id, target_user_id)
    REFERENCES public.campus_memberships(campus_id, user_id) ON DELETE RESTRICT
);

CREATE TABLE public.campus_moderator_role_events (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  moderator_user_id uuid NOT NULL,
  actor_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  actor_database_role name NOT NULL DEFAULT session_user,
  action text NOT NULL CHECK (action IN ('granted', 'revoked', 'membership_deactivated')),
  old_role text NOT NULL CHECK (old_role IN ('member', 'moderator')),
  new_role text NOT NULL CHECK (new_role IN ('member', 'moderator')),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT campus_moderator_role_events_role_change_check CHECK (old_role <> new_role)
);

CREATE TABLE public.platform_escalations (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  campus_id uuid NOT NULL REFERENCES public.campuses(id) ON DELETE RESTRICT,
  report_id uuid NOT NULL,
  submitted_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reported_admin_id uuid NOT NULL,
  reason text NOT NULL CHECK (
    pg_catalog.length(pg_catalog.btrim(reason)) BETWEEN 1 AND 2000
  ),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'resolved', 'dismissed')),
  reviewer_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  resolution_note text NOT NULL DEFAULT ''
    CHECK (pg_catalog.length(resolution_note) <= 2000),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT platform_escalations_report_unique UNIQUE (report_id),
  CONSTRAINT platform_escalations_report_campus_fk
    FOREIGN KEY (report_id, campus_id)
    REFERENCES public.reports(id, campus_id) ON DELETE RESTRICT,
  CONSTRAINT platform_escalations_review_state_check
    CHECK (
      (status = 'pending' AND reviewer_id IS NULL AND reviewed_at IS NULL)
      OR (status <> 'pending' AND reviewer_id IS NOT NULL AND reviewed_at IS NOT NULL)
    )
);

CREATE INDEX campus_email_domains_campus_active_idx
  ON public.campus_email_domains (campus_id, is_active, is_verified);
CREATE INDEX campus_email_domains_domain_active_idx
  ON public.campus_email_domains (domain, is_active, is_verified);
CREATE INDEX campus_memberships_user_status_idx
  ON public.campus_memberships (user_id, status);
CREATE INDEX campus_memberships_campus_role_status_idx
  ON public.campus_memberships (campus_id, role, status);
CREATE INDEX posts_campus_feed_idx
  ON public.posts (campus_id, created_at DESC)
  WHERE status = 'published';
CREATE INDEX posts_campus_category_feed_idx
  ON public.posts (campus_id, category, created_at DESC)
  WHERE status = 'published';
CREATE INDEX post_authors_author_campus_idx
  ON public.post_authors (author_id, campus_id);
CREATE INDEX post_votes_post_campus_idx
  ON public.post_votes (post_id, campus_id);
CREATE INDEX post_votes_voter_campus_idx
  ON public.post_votes (voter_id, campus_id, post_id);
CREATE INDEX poll_options_poll_position_idx
  ON public.poll_options (poll_id, position);
CREATE INDEX poll_votes_option_campus_idx
  ON public.poll_votes (option_id, campus_id);
CREATE INDEX poll_votes_voter_campus_idx
  ON public.poll_votes (voter_id, campus_id, poll_id);
CREATE INDEX comments_post_created_idx
  ON public.comments (post_id, created_at);
CREATE INDEX comments_author_created_idx
  ON public.comments (author_id, created_at DESC);
CREATE INDEX follows_followee_campus_idx
  ON public.follows (followee_id, campus_id, created_at DESC);
CREATE INDEX conversations_campus_last_message_idx
  ON public.conversations (campus_id, last_message_at DESC);
CREATE INDEX conversation_members_user_campus_idx
  ON public.conversation_members (user_id, campus_id, conversation_id)
  WHERE left_at IS NULL;
CREATE INDEX messages_conversation_created_idx
  ON public.messages (conversation_id, created_at);
CREATE INDEX notifications_recipient_created_idx
  ON public.notifications (recipient_id, created_at DESC);
CREATE INDEX notifications_recipient_unread_idx
  ON public.notifications (recipient_id, created_at DESC)
  WHERE NOT is_read;
CREATE INDEX campus_moderator_role_events_campus_created_idx
  ON public.campus_moderator_role_events (campus_id, created_at DESC);
CREATE INDEX platform_escalations_pending_created_idx
  ON public.platform_escalations (created_at DESC)
  WHERE status = 'pending';
CREATE INDEX reports_campus_status_created_idx
  ON public.reports (campus_id, status, created_at);
CREATE INDEX reports_reporter_created_idx
  ON public.reports (reporter_id, created_at DESC);
CREATE INDEX reports_post_target_idx
  ON public.reports (post_id) WHERE post_id IS NOT NULL;
CREATE INDEX reports_comment_target_idx
  ON public.reports (comment_id) WHERE comment_id IS NOT NULL;
CREATE INDEX reports_message_target_idx
  ON public.reports (message_id) WHERE message_id IS NOT NULL;
CREATE INDEX reports_user_target_idx
  ON public.reports (reported_user_id) WHERE reported_user_id IS NOT NULL;
CREATE INDEX moderation_actions_campus_created_idx
  ON public.moderation_actions (campus_id, created_at DESC);
CREATE INDEX moderation_actions_report_idx
  ON public.moderation_actions (report_id, created_at);

CREATE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

CREATE FUNCTION public.reset_role_on_membership_deactivation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  IF OLD.status = 'active' AND NEW.status <> 'active' THEN
    NEW.role := 'member';
  END IF;

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.record_campus_moderator_role_event()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_action text;
BEGIN
  IF OLD.role IS NOT DISTINCT FROM NEW.role THEN
    RETURN NEW;
  END IF;

  IF OLD.status = 'active' AND NEW.status <> 'active' THEN
    v_action := 'membership_deactivated';
  ELSIF OLD.role = 'member' AND NEW.role = 'moderator' THEN
    v_action := 'granted';
  ELSE
    v_action := 'revoked';
  END IF;

  INSERT INTO public.campus_moderator_role_events (
    campus_id,
    moderator_user_id,
    actor_user_id,
    actor_database_role,
    action,
    old_role,
    new_role
  )
  VALUES (
    NEW.campus_id,
    NEW.user_id,
    auth.uid(),
    session_user,
    v_action,
    OLD.role,
    NEW.role
  );

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_display_name text;
BEGIN
  v_display_name := NULLIF(
    pg_catalog.left(pg_catalog.btrim(NEW.raw_user_meta_data ->> 'display_name'), 80),
    ''
  );

  INSERT INTO public.profiles (id, handle, display_name)
  VALUES (
    NEW.id,
    'user_' || pg_catalog.left(pg_catalog.replace(NEW.id::text, '-', ''), 24),
    COALESCE(v_display_name, 'Campus member')
  )
  ON CONFLICT (id) DO NOTHING;

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.current_user_is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.platform_admins AS pa
      WHERE pa.user_id = auth.uid()
    );
$$;

CREATE FUNCTION public.has_active_campus_membership(p_campus_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.campus_memberships AS cm
      JOIN public.campuses AS c ON c.id = cm.campus_id
      WHERE cm.campus_id = p_campus_id
        AND cm.user_id = auth.uid()
        AND cm.status = 'active'
        AND c.status = 'active'
    );
$$;

CREATE FUNCTION public.is_campus_moderator(p_campus_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.campus_memberships AS cm
      JOIN public.campuses AS c ON c.id = cm.campus_id
      WHERE cm.campus_id = p_campus_id
        AND cm.user_id = auth.uid()
        AND cm.status = 'active'
        AND cm.role = 'moderator'
        AND c.status = 'active'
    );
$$;

CREATE FUNCTION public.is_active_campus_member(p_campus_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT p_user_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.campus_memberships AS cm
      JOIN public.campuses AS c ON c.id = cm.campus_id
      WHERE cm.campus_id = p_campus_id
        AND cm.user_id = p_user_id
        AND cm.status = 'active'
        AND c.status = 'active'
    );
$$;

CREATE FUNCTION public.owns_post(p_post_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.post_authors AS pa
      WHERE pa.post_id = p_post_id
        AND pa.author_id = auth.uid()
    );
$$;

CREATE FUNCTION public.can_view_profile(p_profile_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND (
      p_profile_id = auth.uid()
      OR public.current_user_is_platform_admin()
      OR EXISTS (
        SELECT 1
        FROM public.profiles AS target
        JOIN public.campus_memberships AS target_membership
          ON target_membership.user_id = target.id
        JOIN public.campus_memberships AS viewer_membership
          ON viewer_membership.campus_id = target_membership.campus_id
        JOIN public.campuses AS c
          ON c.id = target_membership.campus_id
        WHERE target.id = p_profile_id
          AND target.discoverability = 'campus'
          AND target_membership.status = 'active'
          AND viewer_membership.user_id = auth.uid()
          AND viewer_membership.status = 'active'
          AND c.status = 'active'
      )
    );
$$;

CREATE FUNCTION public.is_conversation_member(p_conversation_id uuid, p_campus_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.conversation_members AS cm
      JOIN public.campus_memberships AS membership
        ON membership.campus_id = cm.campus_id
        AND membership.user_id = cm.user_id
      JOIN public.campuses AS campus
        ON campus.id = cm.campus_id
      WHERE cm.conversation_id = p_conversation_id
        AND cm.campus_id = p_campus_id
        AND cm.user_id = auth.uid()
        AND cm.left_at IS NULL
        AND membership.status = 'active'
        AND campus.status = 'active'
    );
$$;

CREATE FUNCTION public.can_report_target(
  p_campus_id uuid,
  p_post_id uuid,
  p_comment_id uuid,
  p_message_id uuid,
  p_reported_user_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
  SELECT auth.uid() IS NOT NULL
    AND public.has_active_campus_membership(p_campus_id)
    AND (
      (
        p_post_id IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM public.posts AS post
          WHERE post.id = p_post_id
            AND post.campus_id = p_campus_id
            AND post.status = 'published'
        )
      )
      OR (
        p_comment_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM public.comments AS comment
          JOIN public.posts AS post
            ON post.id = comment.post_id
            AND post.campus_id = comment.campus_id
          WHERE comment.id = p_comment_id
            AND comment.campus_id = p_campus_id
            AND comment.status = 'published'
            AND post.status = 'published'
        )
      )
      OR (
        p_message_id IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM public.messages AS message
          WHERE message.id = p_message_id
            AND message.campus_id = p_campus_id
            AND message.status = 'visible'
            AND public.is_conversation_member(message.conversation_id, message.campus_id)
        )
      )
      OR (
        p_reported_user_id IS NOT NULL
        AND public.is_active_campus_member(p_campus_id, p_reported_user_id)
      )
    );
$$;

CREATE FUNCTION public.follow_campus_member(p_campus_id uuid, p_followee_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
BEGIN
  IF auth.uid() IS NULL
    OR p_followee_id IS NULL
    OR p_followee_id = auth.uid()
    OR NOT public.has_active_campus_membership(p_campus_id)
    OR NOT public.is_active_campus_member(p_campus_id, p_followee_id)
  THEN
    RAISE EXCEPTION 'Both users must be active members of this campus';
  END IF;

  INSERT INTO public.follows (campus_id, follower_id, followee_id)
  VALUES (p_campus_id, auth.uid(), p_followee_id)
  ON CONFLICT (campus_id, follower_id, followee_id) DO NOTHING;
END;
$$;

CREATE FUNCTION public.request_campus_membership(p_campus_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_email text;
  v_email_confirmed_at timestamptz;
  v_domain text;
  v_status text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  SELECT u.email, u.email_confirmed_at
  INTO v_email, v_email_confirmed_at
  FROM auth.users AS u
  WHERE u.id = auth.uid();

  IF v_email IS NULL OR v_email !~ '^[^@]+@[^@]+$' THEN
    RAISE EXCEPTION 'A valid account email is required';
  END IF;

  v_domain := pg_catalog.lower(pg_catalog.split_part(v_email, '@', 2));

  IF NOT EXISTS (
    SELECT 1
    FROM public.campuses AS c
    JOIN public.campus_email_domains AS d ON d.campus_id = c.id
    WHERE c.id = p_campus_id
      AND c.status = 'active'
      AND d.domain = v_domain
      AND d.is_active
      AND d.is_verified
      AND d.verified_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'The account email is not eligible for this campus';
  END IF;

  v_status := CASE
    WHEN v_email_confirmed_at IS NOT NULL THEN 'active'
    ELSE 'pending'
  END;

  INSERT INTO public.campus_memberships (campus_id, user_id, status, joined_at)
  VALUES (
    p_campus_id,
    auth.uid(),
    v_status,
    CASE WHEN v_status = 'active' THEN pg_catalog.now() ELSE NULL END
  )
  ON CONFLICT (campus_id, user_id) DO UPDATE
  SET status = CASE
        WHEN public.campus_memberships.status = 'pending'
          AND EXCLUDED.status = 'active' THEN 'active'
        WHEN public.campus_memberships.status = 'left' THEN EXCLUDED.status
        ELSE public.campus_memberships.status
      END,
      joined_at = CASE
        WHEN public.campus_memberships.status IN ('pending', 'left')
          THEN CASE WHEN EXCLUDED.status = 'active' THEN pg_catalog.now() ELSE NULL END
        ELSE public.campus_memberships.joined_at
      END,
      role = CASE
        WHEN public.campus_memberships.status = 'left' THEN 'member'
        ELSE public.campus_memberships.role
      END,
      updated_at = pg_catalog.now()
  RETURNING status INTO v_status;

  RETURN v_status;
END;
$$;

CREATE FUNCTION public.leave_campus(p_campus_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  UPDATE public.campus_memberships
  SET status = 'left'
  WHERE campus_id = p_campus_id
    AND user_id = auth.uid()
    AND status = 'active';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'An active campus membership is required to leave';
  END IF;
END;
$$;

CREATE FUNCTION public.grant_campus_moderator(p_campus_id uuid, p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_membership_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.current_user_is_platform_admin() THEN
    RAISE EXCEPTION 'Platform administrator permission is required';
  END IF;

  UPDATE public.campus_memberships AS membership
  SET role = 'moderator'
  FROM public.campuses AS campus
  WHERE membership.campus_id = p_campus_id
    AND membership.user_id = p_user_id
    AND membership.status = 'active'
    AND campus.id = membership.campus_id
    AND campus.status = 'active'
  RETURNING membership.id INTO v_membership_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'An active membership in an active campus is required';
  END IF;
END;
$$;

CREATE FUNCTION public.revoke_campus_moderator(p_campus_id uuid, p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_membership_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.current_user_is_platform_admin() THEN
    RAISE EXCEPTION 'Platform administrator permission is required';
  END IF;

  UPDATE public.campus_memberships
  SET role = 'member'
  WHERE campus_id = p_campus_id
    AND user_id = p_user_id
  RETURNING id INTO v_membership_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Campus membership does not exist';
  END IF;
END;
$$;

CREATE FUNCTION public.create_campus_post(
  p_campus_id uuid,
  p_category text,
  p_title text,
  p_body text,
  p_is_anonymous boolean DEFAULT false,
  p_poll_options text[] DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_post_id uuid;
  v_body text;
  v_title text;
  v_poll_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_active_campus_membership(p_campus_id) THEN
    RAISE EXCEPTION 'An active campus membership is required';
  END IF;

  IF p_category IS NULL OR p_category NOT IN ('confessions', 'study', 'events', 'help') THEN
    RAISE EXCEPTION 'Unsupported post category';
  END IF;

  v_title := NULLIF(pg_catalog.btrim(p_title), '');
  v_body := COALESCE(
    NULLIF(pg_catalog.btrim(p_body), ''),
    v_title
  );

  IF v_body IS NULL OR pg_catalog.length(v_body) > 500 THEN
    RAISE EXCEPTION 'Post body must contain between 1 and 500 characters';
  END IF;

  IF v_title IS NOT NULL AND pg_catalog.length(v_title) > 160 THEN
    RAISE EXCEPTION 'Post title must be at most 160 characters';
  END IF;

  IF p_poll_options IS NOT NULL THEN
    IF pg_catalog.cardinality(p_poll_options) NOT BETWEEN 2 AND 4
      OR EXISTS (
        SELECT 1
        FROM pg_catalog.unnest(p_poll_options) AS options(option_value)
        WHERE pg_catalog.length(pg_catalog.btrim(option_value)) NOT BETWEEN 1 AND 120
      )
      OR (
        SELECT pg_catalog.count(DISTINCT pg_catalog.lower(pg_catalog.btrim(option_value)))
        FROM pg_catalog.unnest(p_poll_options) AS options(option_value)
      ) <> pg_catalog.cardinality(p_poll_options)
    THEN
      RAISE EXCEPTION 'Polls require 2 to 4 distinct non-empty options';
    END IF;
  END IF;

  INSERT INTO public.posts (campus_id, category, title, body, is_anonymous)
  VALUES (p_campus_id, p_category, v_title, v_body, COALESCE(p_is_anonymous, false))
  RETURNING id INTO v_post_id;

  INSERT INTO public.post_authors (post_id, campus_id, author_id)
  VALUES (v_post_id, p_campus_id, auth.uid());

  IF p_poll_options IS NOT NULL THEN
    INSERT INTO public.polls (post_id, campus_id)
    VALUES (v_post_id, p_campus_id)
    RETURNING id INTO v_poll_id;

    INSERT INTO public.poll_options (poll_id, campus_id, label, position)
    SELECT
      v_poll_id,
      p_campus_id,
      pg_catalog.btrim(option_value),
      option_position::smallint
    FROM pg_catalog.unnest(p_poll_options) WITH ORDINALITY AS option_row(option_value, option_position);
  END IF;

  RETURN v_post_id;
END;
$$;

CREATE FUNCTION public.cast_poll_vote(p_poll_id uuid, p_option_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_campus_id uuid;
  v_post_status text;
  v_ends_at timestamptz;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  SELECT poll.campus_id, post.status, poll.ends_at
  INTO v_campus_id, v_post_status, v_ends_at
  FROM public.polls AS poll
  JOIN public.posts AS post ON post.id = poll.post_id
  WHERE poll.id = p_poll_id
  FOR UPDATE OF poll;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Poll does not exist';
  END IF;

  IF NOT public.has_active_campus_membership(v_campus_id)
    OR v_post_status <> 'published'
    OR (v_ends_at IS NOT NULL AND v_ends_at <= pg_catalog.now())
  THEN
    RAISE EXCEPTION 'Poll is not available for voting';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.poll_options AS option_row
    WHERE option_row.id = p_option_id
      AND option_row.poll_id = p_poll_id
      AND option_row.campus_id = v_campus_id
  ) THEN
    RAISE EXCEPTION 'The selected option does not belong to this poll';
  END IF;

  INSERT INTO public.poll_votes (poll_id, campus_id, option_id, voter_id)
  VALUES (p_poll_id, v_campus_id, p_option_id, auth.uid())
  ON CONFLICT (poll_id, voter_id) DO UPDATE
  SET option_id = EXCLUDED.option_id,
      updated_at = pg_catalog.now();

  RETURN p_option_id;
END;
$$;

CREATE FUNCTION public.get_poll_results(p_poll_id uuid)
RETURNS TABLE (option_id uuid, label text, votes bigint, total_votes bigint)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_campus_id uuid;
  v_post_status text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  SELECT poll.campus_id, post.status
  INTO v_campus_id, v_post_status
  FROM public.polls AS poll
  JOIN public.posts AS post ON post.id = poll.post_id
  WHERE poll.id = p_poll_id;

  IF NOT FOUND OR NOT public.has_active_campus_membership(v_campus_id)
    OR v_post_status <> 'published'
  THEN
    RAISE EXCEPTION 'Poll is not available';
  END IF;

  RETURN QUERY
  WITH option_counts AS (
    SELECT option_row.id, option_row.label, option_row.position,
      pg_catalog.count(vote.voter_id)::bigint AS vote_count
    FROM public.poll_options AS option_row
    LEFT JOIN public.poll_votes AS vote
      ON vote.poll_id = option_row.poll_id
      AND vote.option_id = option_row.id
    WHERE option_row.poll_id = p_poll_id
    GROUP BY option_row.id, option_row.label, option_row.position
  )
  SELECT
    option_counts.id,
    option_counts.label,
    option_counts.vote_count,
    pg_catalog.sum(option_counts.vote_count) OVER ()::bigint
  FROM option_counts
  ORDER BY option_counts.position;
END;
$$;

CREATE FUNCTION public.get_post_vote_summary(p_post_ids uuid[])
RETURNS TABLE (post_id uuid, upvotes bigint, downvotes bigint, my_vote smallint)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  IF p_post_ids IS NULL
    OR pg_catalog.cardinality(p_post_ids) NOT BETWEEN 1 AND 100
  THEN
    RAISE EXCEPTION 'Provide between 1 and 100 post IDs';
  END IF;

  RETURN QUERY
  SELECT
    post.id,
    pg_catalog.count(vote.voter_id) FILTER (WHERE vote.vote = 1)::bigint,
    pg_catalog.count(vote.voter_id) FILTER (WHERE vote.vote = -1)::bigint,
    COALESCE(
      pg_catalog.max(vote.vote) FILTER (WHERE vote.voter_id = auth.uid()),
      0
    )::smallint
  FROM public.posts AS post
  LEFT JOIN public.post_votes AS vote
    ON vote.post_id = post.id
    AND vote.campus_id = post.campus_id
  WHERE post.id = ANY (p_post_ids)
    AND post.status = 'published'
    AND public.has_active_campus_membership(post.campus_id)
  GROUP BY post.id;
END;
$$;

CREATE FUNCTION public.create_conversation(p_campus_id uuid, p_member_ids uuid[])
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_conversation_id uuid;
  v_member_count integer;
  v_valid_member_count integer;
  v_kind text;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_active_campus_membership(p_campus_id) THEN
    RAISE EXCEPTION 'An active campus membership is required';
  END IF;

  v_member_count := COALESCE(pg_catalog.cardinality(p_member_ids), 0);

  IF v_member_count NOT BETWEEN 1 AND 49
    OR auth.uid() = ANY (p_member_ids)
    OR (
      SELECT pg_catalog.count(DISTINCT member_id)
      FROM pg_catalog.unnest(p_member_ids) AS requested(member_id)
    ) <> v_member_count
  THEN
    RAISE EXCEPTION 'Provide 1 to 49 distinct other campus members';
  END IF;

  SELECT pg_catalog.count(*)::integer
  INTO v_valid_member_count
  FROM pg_catalog.unnest(p_member_ids) AS requested(user_id)
  JOIN public.campus_memberships AS membership
    ON membership.user_id = requested.user_id
    AND membership.campus_id = p_campus_id
    AND membership.status = 'active';

  IF v_valid_member_count <> v_member_count THEN
    RAISE EXCEPTION 'Every conversation participant must be active in this campus';
  END IF;

  v_kind := CASE WHEN v_member_count = 1 THEN 'direct' ELSE 'group' END;

  INSERT INTO public.conversations (campus_id, kind, created_by)
  VALUES (p_campus_id, v_kind, auth.uid())
  RETURNING id INTO v_conversation_id;

  INSERT INTO public.conversation_members (conversation_id, campus_id, user_id, last_read_at)
  VALUES (v_conversation_id, p_campus_id, auth.uid(), pg_catalog.now());

  INSERT INTO public.conversation_members (conversation_id, campus_id, user_id)
  SELECT v_conversation_id, p_campus_id, requested.user_id
  FROM pg_catalog.unnest(p_member_ids) AS requested(user_id);

  RETURN v_conversation_id;
END;
$$;

CREATE FUNCTION public.send_message(p_conversation_id uuid, p_body text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_campus_id uuid;
  v_message_id uuid;
  v_body text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  v_body := NULLIF(pg_catalog.btrim(p_body), '');

  IF v_body IS NULL OR pg_catalog.length(v_body) > 4000 THEN
    RAISE EXCEPTION 'Message must contain between 1 and 4000 characters';
  END IF;

  SELECT conversation.campus_id
  INTO v_campus_id
  FROM public.conversations AS conversation
  WHERE conversation.id = p_conversation_id;

  IF NOT FOUND OR NOT public.is_conversation_member(p_conversation_id, v_campus_id) THEN
    RAISE EXCEPTION 'An active conversation membership is required';
  END IF;

  INSERT INTO public.messages (conversation_id, campus_id, sender_id, body)
  VALUES (p_conversation_id, v_campus_id, auth.uid(), v_body)
  RETURNING id INTO v_message_id;

  RETURN v_message_id;
END;
$$;

CREATE FUNCTION public.resolve_report(p_report_id uuid, p_action text, p_notes text DEFAULT '')
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_report public.reports%ROWTYPE;
  v_target_user_id uuid;
  v_action_id uuid;
  v_notes text := COALESCE(pg_catalog.btrim(p_notes), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  IF pg_catalog.length(v_notes) > 2000 THEN
    RAISE EXCEPTION 'Moderation notes must be at most 2000 characters';
  END IF;

  SELECT report.*
  INTO v_report
  FROM public.reports AS report
  WHERE report.id = p_report_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Report does not exist';
  END IF;

  IF NOT public.current_user_is_platform_admin()
    AND NOT public.is_campus_moderator(v_report.campus_id)
  THEN
    RAISE EXCEPTION 'Campus moderator permission is required';
  END IF;

  IF v_report.status <> 'pending' THEN
    RAISE EXCEPTION 'Report has already been resolved';
  END IF;

  IF p_action IS NULL OR p_action NOT IN (
    'dismiss_report', 'hide_post', 'remove_post', 'remove_comment',
    'remove_message', 'warn_member', 'suspend_member'
  ) THEN
    RAISE EXCEPTION 'Unsupported moderation action';
  END IF;

  IF p_action = 'hide_post' OR p_action = 'remove_post' THEN
    IF v_report.post_id IS NULL THEN
      RAISE EXCEPTION 'This action requires a post report';
    END IF;

    UPDATE public.posts
    SET status = CASE WHEN p_action = 'hide_post' THEN 'hidden' ELSE 'removed' END
    WHERE id = v_report.post_id AND campus_id = v_report.campus_id;
  ELSIF p_action = 'remove_comment' THEN
    IF v_report.comment_id IS NULL THEN
      RAISE EXCEPTION 'This action requires a comment report';
    END IF;

    UPDATE public.comments
    SET status = 'removed'
    WHERE id = v_report.comment_id AND campus_id = v_report.campus_id;
  ELSIF p_action = 'remove_message' THEN
    IF v_report.message_id IS NULL THEN
      RAISE EXCEPTION 'This action requires a message report';
    END IF;

    UPDATE public.messages
    SET status = 'removed'
    WHERE id = v_report.message_id AND campus_id = v_report.campus_id;
  ELSIF p_action IN ('warn_member', 'suspend_member') THEN
    v_target_user_id := v_report.reported_user_id;

    IF v_target_user_id IS NULL AND v_report.post_id IS NOT NULL THEN
      SELECT author.author_id INTO v_target_user_id
      FROM public.post_authors AS author
      WHERE author.post_id = v_report.post_id
        AND author.campus_id = v_report.campus_id;
    ELSIF v_target_user_id IS NULL AND v_report.comment_id IS NOT NULL THEN
      SELECT comment.author_id INTO v_target_user_id
      FROM public.comments AS comment
      WHERE comment.id = v_report.comment_id
        AND comment.campus_id = v_report.campus_id;
    ELSIF v_target_user_id IS NULL AND v_report.message_id IS NOT NULL THEN
      SELECT message.sender_id INTO v_target_user_id
      FROM public.messages AS message
      WHERE message.id = v_report.message_id
        AND message.campus_id = v_report.campus_id;
    END IF;

    IF v_target_user_id IS NULL THEN
      RAISE EXCEPTION 'The reported account identity is unavailable';
    END IF;

    IF v_target_user_id = auth.uid()
      AND NOT public.current_user_is_platform_admin()
    THEN
      RAISE EXCEPTION 'Moderators cannot take this action against themselves';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM public.platform_admins AS platform_admin
      WHERE platform_admin.user_id = v_target_user_id
    ) AND NOT public.current_user_is_platform_admin() THEN
      RAISE EXCEPTION 'Only a platform administrator may act on another platform administrator';
    END IF;

    IF EXISTS (
      SELECT 1
      FROM public.campus_memberships AS membership
      WHERE membership.campus_id = v_report.campus_id
        AND membership.user_id = v_target_user_id
        AND membership.role = 'moderator'
    ) AND NOT public.current_user_is_platform_admin() THEN
      RAISE EXCEPTION 'Only a platform administrator may act on a campus moderator';
    END IF;

    IF p_action = 'suspend_member' THEN
      UPDATE public.campus_memberships
      SET status = 'suspended'
      WHERE campus_id = v_report.campus_id
        AND user_id = v_target_user_id;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'The reported account has no membership in this campus';
      END IF;
    END IF;
  END IF;

  INSERT INTO public.moderation_actions (
    campus_id,
    report_id,
    moderator_id,
    action_type,
    target_post_id,
    target_comment_id,
    target_message_id,
    target_user_id,
    notes
  )
  VALUES (
    v_report.campus_id,
    v_report.id,
    auth.uid(),
    p_action,
    CASE WHEN p_action IN ('hide_post', 'remove_post') THEN v_report.post_id END,
    CASE WHEN p_action = 'remove_comment' THEN v_report.comment_id END,
    CASE WHEN p_action = 'remove_message' THEN v_report.message_id END,
    CASE WHEN p_action IN ('warn_member', 'suspend_member') THEN v_target_user_id END,
    v_notes
  )
  RETURNING id INTO v_action_id;

  UPDATE public.reports
  SET status = CASE WHEN p_action = 'dismiss_report' THEN 'dismissed' ELSE 'actioned' END,
      reviewer_id = auth.uid(),
      reviewed_at = pg_catalog.now(),
      updated_at = pg_catalog.now()
  WHERE id = v_report.id;

  RETURN v_action_id;
END;
$$;

CREATE FUNCTION public.get_reported_message(p_report_id uuid)
RETURNS TABLE (sender_id uuid, body text, sent_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_campus_id uuid;
  v_message_id uuid;
  v_status text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  SELECT report.campus_id, report.message_id, report.status
  INTO v_campus_id, v_message_id, v_status
  FROM public.reports AS report
  WHERE report.id = p_report_id;

  IF NOT FOUND OR v_message_id IS NULL OR v_status <> 'pending' THEN
    RAISE EXCEPTION 'Pending message report does not exist';
  END IF;

  IF NOT public.current_user_is_platform_admin()
    AND NOT public.is_campus_moderator(v_campus_id)
  THEN
    RAISE EXCEPTION 'Campus moderator permission is required';
  END IF;

  INSERT INTO public.moderation_actions (
    campus_id, report_id, moderator_id, action_type, target_message_id, notes
  )
  VALUES (
    v_campus_id, p_report_id, auth.uid(), 'view_report_evidence', v_message_id,
    'Reported message evidence viewed'
  );

  RETURN QUERY
  SELECT message.sender_id, message.body, message.created_at
  FROM public.messages AS message
  WHERE message.id = v_message_id
    AND message.campus_id = v_campus_id;
END;
$$;

CREATE FUNCTION public.escalate_platform_admin_report(p_report_id uuid, p_reason text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_report public.reports%ROWTYPE;
  v_target_user_id uuid;
  v_escalation_id uuid;
  v_reason text := pg_catalog.btrim(COALESCE(p_reason, ''));
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication is required';
  END IF;

  IF pg_catalog.length(v_reason) NOT BETWEEN 1 AND 2000 THEN
    RAISE EXCEPTION 'Escalation reason must be between 1 and 2000 characters';
  END IF;

  SELECT report.*
  INTO v_report
  FROM public.reports AS report
  WHERE report.id = p_report_id
  FOR SHARE;

  IF NOT FOUND OR v_report.status <> 'pending' THEN
    RAISE EXCEPTION 'Pending report does not exist';
  END IF;

  IF NOT public.is_campus_moderator(v_report.campus_id) THEN
    RAISE EXCEPTION 'An active campus moderator is required';
  END IF;

  v_target_user_id := v_report.reported_user_id;

  IF v_target_user_id IS NULL AND v_report.post_id IS NOT NULL THEN
    SELECT author.author_id INTO v_target_user_id
    FROM public.post_authors AS author
    WHERE author.post_id = v_report.post_id
      AND author.campus_id = v_report.campus_id;
  ELSIF v_target_user_id IS NULL AND v_report.comment_id IS NOT NULL THEN
    SELECT comment.author_id INTO v_target_user_id
    FROM public.comments AS comment
    WHERE comment.id = v_report.comment_id
      AND comment.campus_id = v_report.campus_id;
  ELSIF v_target_user_id IS NULL AND v_report.message_id IS NOT NULL THEN
    SELECT message.sender_id INTO v_target_user_id
    FROM public.messages AS message
    WHERE message.id = v_report.message_id
      AND message.campus_id = v_report.campus_id;
  END IF;

  IF v_target_user_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.platform_admins AS platform_admin
    WHERE platform_admin.user_id = v_target_user_id
  ) THEN
    RAISE EXCEPTION 'Report does not concern a platform administrator';
  END IF;

  INSERT INTO public.platform_escalations (
    campus_id, report_id, submitted_by, reported_admin_id, reason
  )
  VALUES (
    v_report.campus_id, v_report.id, auth.uid(), v_target_user_id, v_reason
  )
  RETURNING id INTO v_escalation_id;

  RETURN v_escalation_id;
END;
$$;

CREATE FUNCTION public.review_platform_escalation(
  p_escalation_id uuid,
  p_status text,
  p_resolution_note text DEFAULT ''
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_escalation_id uuid;
  v_resolution_note text := pg_catalog.btrim(COALESCE(p_resolution_note, ''));
BEGIN
  IF auth.uid() IS NULL OR NOT public.current_user_is_platform_admin() THEN
    RAISE EXCEPTION 'Platform administrator permission is required';
  END IF;

  IF p_status IS NULL OR p_status NOT IN ('resolved', 'dismissed') THEN
    RAISE EXCEPTION 'Unsupported escalation review status';
  END IF;

  IF pg_catalog.length(v_resolution_note) > 2000 THEN
    RAISE EXCEPTION 'Resolution note must be at most 2000 characters';
  END IF;

  UPDATE public.platform_escalations
  SET status = p_status,
      reviewer_id = auth.uid(),
      reviewed_at = pg_catalog.now(),
      resolution_note = v_resolution_note
  WHERE id = p_escalation_id
    AND status = 'pending'
  RETURNING id INTO v_escalation_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending platform escalation does not exist';
  END IF;

  RETURN v_escalation_id;
END;
$$;

CREATE FUNCTION public.create_notifications_for_comment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
DECLARE
  v_author_id uuid;
BEGIN
  SELECT author.author_id INTO v_author_id
  FROM public.post_authors AS author
  WHERE author.post_id = NEW.post_id
    AND author.campus_id = NEW.campus_id;

  IF v_author_id IS NOT NULL AND v_author_id <> NEW.author_id THEN
    INSERT INTO public.notifications (
      recipient_id, campus_id, actor_id, notification_type,
      title, body, post_id, comment_id
    )
    VALUES (
      v_author_id, NEW.campus_id, NEW.author_id, 'comment',
      'New comment on your post', 'A campus member commented on your post.',
      NEW.post_id, NEW.id
    );
  END IF;

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.create_notifications_for_follow()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
BEGIN
  INSERT INTO public.notifications (
    recipient_id, campus_id, actor_id, notification_type, title, body
  )
  VALUES (
    NEW.followee_id, NEW.campus_id, NEW.follower_id, 'follow',
    'New follower', 'A campus member followed you.'
  );

  RETURN NEW;
END;
$$;

CREATE FUNCTION public.after_message_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth
AS $$
BEGIN
  UPDATE public.conversations
  SET last_message_at = NEW.created_at,
      updated_at = pg_catalog.now()
  WHERE id = NEW.conversation_id
    AND campus_id = NEW.campus_id;

  INSERT INTO public.notifications (
    recipient_id, campus_id, actor_id, notification_type,
    title, body, conversation_id
  )
  SELECT
    member.user_id, NEW.campus_id, NEW.sender_id, 'message',
    'New message', 'You received a new message.', NEW.conversation_id
  FROM public.conversation_members AS member
  JOIN public.campus_memberships AS membership
    ON membership.campus_id = member.campus_id
    AND membership.user_id = member.user_id
  WHERE member.conversation_id = NEW.conversation_id
    AND member.campus_id = NEW.campus_id
    AND member.user_id <> NEW.sender_id
    AND member.left_at IS NULL
    AND membership.status = 'active';

  RETURN NEW;
END;
$$;

CREATE TRIGGER auth_user_profile_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_auth_user();

CREATE TRIGGER campuses_set_updated_at
  BEFORE UPDATE ON public.campuses
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER campus_email_domains_set_updated_at
  BEFORE UPDATE ON public.campus_email_domains
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER campus_memberships_set_updated_at
  BEFORE UPDATE ON public.campus_memberships
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER campus_memberships_reset_role_on_deactivation
  BEFORE UPDATE OF status ON public.campus_memberships
  FOR EACH ROW EXECUTE FUNCTION public.reset_role_on_membership_deactivation();
CREATE TRIGGER campus_memberships_record_moderator_role_event
  AFTER UPDATE OF role, status ON public.campus_memberships
  FOR EACH ROW WHEN (OLD.role IS DISTINCT FROM NEW.role)
  EXECUTE FUNCTION public.record_campus_moderator_role_event();
CREATE TRIGGER posts_set_updated_at
  BEFORE UPDATE ON public.posts
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER post_votes_set_updated_at
  BEFORE UPDATE ON public.post_votes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER polls_set_updated_at
  BEFORE UPDATE ON public.polls
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER poll_votes_set_updated_at
  BEFORE UPDATE ON public.poll_votes
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER comments_set_updated_at
  BEFORE UPDATE ON public.comments
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER conversations_set_updated_at
  BEFORE UPDATE ON public.conversations
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER messages_set_updated_at
  BEFORE UPDATE ON public.messages
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER reports_set_updated_at
  BEFORE UPDATE ON public.reports
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER comments_notify_post_author
  AFTER INSERT ON public.comments
  FOR EACH ROW WHEN (NEW.status = 'published')
  EXECUTE FUNCTION public.create_notifications_for_comment();
CREATE TRIGGER follows_notify_followee
  AFTER INSERT ON public.follows
  FOR EACH ROW EXECUTE FUNCTION public.create_notifications_for_follow();
CREATE TRIGGER messages_update_conversation_and_notify
  AFTER INSERT ON public.messages
  FOR EACH ROW EXECUTE FUNCTION public.after_message_insert();

ALTER TABLE public.campuses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campus_email_domains ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campus_memberships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.post_authors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.post_votes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.polls ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.poll_options ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.poll_votes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.comments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.follows ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.conversation_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.moderation_actions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campus_moderator_role_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_escalations ENABLE ROW LEVEL SECURITY;

CREATE POLICY campuses_read_active
  ON public.campuses FOR SELECT TO authenticated
  USING (status = 'active' OR public.current_user_is_platform_admin());
CREATE POLICY campuses_admin_insert
  ON public.campuses FOR INSERT TO authenticated
  WITH CHECK (public.current_user_is_platform_admin());
CREATE POLICY campuses_admin_update
  ON public.campuses FOR UPDATE TO authenticated
  USING (public.current_user_is_platform_admin())
  WITH CHECK (public.current_user_is_platform_admin());

CREATE POLICY campus_email_domains_admin_all
  ON public.campus_email_domains FOR ALL TO authenticated
  USING (public.current_user_is_platform_admin())
  WITH CHECK (public.current_user_is_platform_admin());

CREATE POLICY profiles_read_visible
  ON public.profiles FOR SELECT TO authenticated
  USING (public.can_view_profile(id));
CREATE POLICY profiles_update_self
  ON public.profiles FOR UPDATE TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

CREATE POLICY campus_memberships_read_own_or_authorized
  ON public.campus_memberships FOR SELECT TO authenticated
  USING (
    user_id = auth.uid()
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );

CREATE POLICY posts_read_campus
  ON public.posts FOR SELECT TO authenticated
  USING (
    (
      public.has_active_campus_membership(campus_id)
      AND (status = 'published' OR public.owns_post(id))
    )
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY posts_update_own_published
  ON public.posts FOR UPDATE TO authenticated
  USING (
    status = 'published'
    AND public.has_active_campus_membership(campus_id)
    AND public.owns_post(id)
  )
  WITH CHECK (
    public.has_active_campus_membership(campus_id)
    AND public.owns_post(id)
  );

CREATE POLICY post_authors_read_authorized
  ON public.post_authors FOR SELECT TO authenticated
  USING (
    author_id = auth.uid()
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
    OR (
      public.has_active_campus_membership(campus_id)
      AND EXISTS (
        SELECT 1
        FROM public.posts AS post
        WHERE post.id = post_id
          AND post.campus_id = post_authors.campus_id
          AND post.is_anonymous = false
          AND post.status = 'published'
      )
    )
  );

CREATE POLICY post_votes_read_own
  ON public.post_votes FOR SELECT TO authenticated
  USING (voter_id = auth.uid() AND public.has_active_campus_membership(campus_id));
CREATE POLICY post_votes_insert_own
  ON public.post_votes FOR INSERT TO authenticated
  WITH CHECK (
    voter_id = auth.uid()
    AND public.has_active_campus_membership(campus_id)
    AND EXISTS (
      SELECT 1 FROM public.posts AS post
      WHERE post.id = post_id
        AND post.campus_id = post_votes.campus_id
        AND post.status = 'published'
    )
  );
CREATE POLICY post_votes_update_own
  ON public.post_votes FOR UPDATE TO authenticated
  USING (voter_id = auth.uid() AND public.has_active_campus_membership(campus_id))
  WITH CHECK (
    voter_id = auth.uid()
    AND public.has_active_campus_membership(campus_id)
    AND EXISTS (
      SELECT 1 FROM public.posts AS post
      WHERE post.id = post_id
        AND post.campus_id = post_votes.campus_id
        AND post.status = 'published'
    )
  );
CREATE POLICY post_votes_delete_own
  ON public.post_votes FOR DELETE TO authenticated
  USING (voter_id = auth.uid() AND public.has_active_campus_membership(campus_id));

CREATE POLICY polls_read_campus
  ON public.polls FOR SELECT TO authenticated
  USING (
    (
      public.has_active_campus_membership(campus_id)
      AND EXISTS (
        SELECT 1 FROM public.posts AS post
        WHERE post.id = post_id
          AND post.campus_id = polls.campus_id
          AND post.status = 'published'
      )
    )
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY poll_options_read_campus
  ON public.poll_options FOR SELECT TO authenticated
  USING (
    (
      public.has_active_campus_membership(campus_id)
      AND EXISTS (
        SELECT 1
        FROM public.polls AS poll
        JOIN public.posts AS post
          ON post.id = poll.post_id
          AND post.campus_id = poll.campus_id
        WHERE poll.id = poll_id
          AND poll.campus_id = poll_options.campus_id
          AND post.status = 'published'
      )
    )
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY poll_votes_read_own
  ON public.poll_votes FOR SELECT TO authenticated
  USING (
    voter_id = auth.uid()
    AND public.has_active_campus_membership(campus_id)
    AND EXISTS (
      SELECT 1
      FROM public.polls AS poll
      JOIN public.posts AS post
        ON post.id = poll.post_id
        AND post.campus_id = poll.campus_id
      WHERE poll.id = poll_id
        AND poll.campus_id = poll_votes.campus_id
        AND post.status = 'published'
    )
  );

CREATE POLICY comments_read_campus
  ON public.comments FOR SELECT TO authenticated
  USING (
    (
      public.has_active_campus_membership(campus_id)
      AND status = 'published'
      AND EXISTS (
        SELECT 1 FROM public.posts AS post
        WHERE post.id = post_id
          AND post.campus_id = comments.campus_id
          AND post.status = 'published'
      )
    )
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY comments_insert_campus
  ON public.comments FOR INSERT TO authenticated
  WITH CHECK (
    author_id = auth.uid()
    AND status = 'published'
    AND public.has_active_campus_membership(campus_id)
    AND EXISTS (
      SELECT 1 FROM public.posts AS post
      WHERE post.id = post_id
        AND post.campus_id = comments.campus_id
        AND post.status = 'published'
    )
  );
CREATE POLICY comments_update_own
  ON public.comments FOR UPDATE TO authenticated
  USING (
    author_id = auth.uid()
    AND status = 'published'
    AND public.has_active_campus_membership(campus_id)
  )
  WITH CHECK (
    author_id = auth.uid()
    AND public.has_active_campus_membership(campus_id)
  );
CREATE POLICY comments_delete_own
  ON public.comments FOR DELETE TO authenticated
  USING (author_id = auth.uid() AND public.has_active_campus_membership(campus_id));

CREATE POLICY follows_read_related
  ON public.follows FOR SELECT TO authenticated
  USING (
    (follower_id = auth.uid() OR followee_id = auth.uid())
    AND public.has_active_campus_membership(campus_id)
  );
CREATE POLICY follows_delete_self
  ON public.follows FOR DELETE TO authenticated
  USING (follower_id = auth.uid() AND public.has_active_campus_membership(campus_id));

CREATE POLICY conversations_read_members
  ON public.conversations FOR SELECT TO authenticated
  USING (public.is_conversation_member(id, campus_id));
CREATE POLICY conversation_members_read_members
  ON public.conversation_members FOR SELECT TO authenticated
  USING (public.is_conversation_member(conversation_id, campus_id));
CREATE POLICY conversation_members_update_last_read
  ON public.conversation_members FOR UPDATE TO authenticated
  USING (
    user_id = auth.uid()
    AND left_at IS NULL
    AND public.has_active_campus_membership(campus_id)
  )
  WITH CHECK (
    user_id = auth.uid()
    AND left_at IS NULL
    AND public.has_active_campus_membership(campus_id)
  );

CREATE POLICY messages_read_participants_only
  ON public.messages FOR SELECT TO authenticated
  USING (
    status = 'visible'
    AND public.is_conversation_member(conversation_id, campus_id)
  );

CREATE POLICY notifications_read_recipient
  ON public.notifications FOR SELECT TO authenticated
  USING (recipient_id = auth.uid());
CREATE POLICY notifications_update_read_state
  ON public.notifications FOR UPDATE TO authenticated
  USING (recipient_id = auth.uid())
  WITH CHECK (recipient_id = auth.uid());

CREATE POLICY reports_read_reporter_or_reviewers
  ON public.reports FOR SELECT TO authenticated
  USING (
    reporter_id = auth.uid()
    OR public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY reports_insert_own
  ON public.reports FOR INSERT TO authenticated
  WITH CHECK (
    reporter_id = auth.uid()
    AND status = 'pending'
    AND reviewer_id IS NULL
    AND reviewed_at IS NULL
    AND public.can_report_target(
      campus_id, post_id, comment_id, message_id, reported_user_id
    )
  );

CREATE POLICY moderation_actions_read_reviewers
  ON public.moderation_actions FOR SELECT TO authenticated
  USING (
    public.is_campus_moderator(campus_id)
    OR public.current_user_is_platform_admin()
  );
CREATE POLICY campus_moderator_role_events_read_platform_admins
  ON public.campus_moderator_role_events FOR SELECT TO authenticated
  USING (public.current_user_is_platform_admin());
CREATE POLICY platform_escalations_read_platform_admins
  ON public.platform_escalations FOR SELECT TO authenticated
  USING (public.current_user_is_platform_admin());

REVOKE ALL ON TABLE
  public.campuses,
  public.campus_email_domains,
  public.profiles,
  public.campus_memberships,
  public.platform_admins,
  public.posts,
  public.post_authors,
  public.post_votes,
  public.polls,
  public.poll_options,
  public.poll_votes,
  public.comments,
  public.follows,
  public.conversations,
  public.conversation_members,
  public.messages,
  public.notifications,
  public.reports,
  public.moderation_actions,
  public.campus_moderator_role_events,
  public.platform_escalations
FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE ON public.campuses TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.campus_email_domains TO authenticated;
GRANT SELECT ON public.profiles TO authenticated;
GRANT UPDATE (handle, display_name, bio, avatar_url, discoverability, push_notifications_enabled)
  ON public.profiles TO authenticated;
GRANT SELECT ON public.campus_memberships TO authenticated;
GRANT SELECT (id, campus_id, category, title, body, is_anonymous, status, created_at, updated_at)
  ON public.posts TO authenticated;
GRANT UPDATE (category, title, body) ON public.posts TO authenticated;
GRANT SELECT ON public.post_authors TO authenticated;
GRANT SELECT (post_id, campus_id, vote, created_at, updated_at),
  INSERT (post_id, campus_id, vote),
  UPDATE (vote),
  DELETE ON public.post_votes TO authenticated;
GRANT SELECT ON public.polls, public.poll_options TO authenticated;
GRANT SELECT (poll_id, campus_id, option_id, created_at, updated_at)
  ON public.poll_votes TO authenticated;
GRANT SELECT ON public.comments TO authenticated;
GRANT INSERT (post_id, campus_id, body), UPDATE (body), DELETE
  ON public.comments TO authenticated;
GRANT SELECT ON public.follows TO authenticated;
GRANT DELETE ON public.follows TO authenticated;
GRANT SELECT ON public.conversations, public.conversation_members TO authenticated;
GRANT UPDATE (last_read_at) ON public.conversation_members TO authenticated;
GRANT SELECT ON public.messages TO authenticated;
GRANT SELECT ON public.notifications TO authenticated;
GRANT UPDATE (is_read, read_at) ON public.notifications TO authenticated;
GRANT SELECT ON public.reports TO authenticated;
GRANT INSERT (campus_id, post_id, comment_id, message_id, reported_user_id, category, details)
  ON public.reports TO authenticated;
GRANT SELECT ON public.moderation_actions TO authenticated;
GRANT SELECT ON public.campus_moderator_role_events, public.platform_escalations TO authenticated;

REVOKE ALL ON FUNCTION public.set_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reset_role_on_membership_deactivation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.record_campus_moderator_role_event() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_notifications_for_comment() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_notifications_for_follow() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.after_message_insert() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.current_user_is_platform_admin() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.has_active_campus_membership(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.is_campus_moderator(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.is_active_campus_member(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.owns_post(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.can_view_profile(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.is_conversation_member(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.can_report_target(uuid, uuid, uuid, uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.request_campus_membership(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_campus_post(uuid, text, text, text, boolean, text[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cast_poll_vote(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_poll_results(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_post_vote_summary(uuid[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.create_conversation(uuid, uuid[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.send_message(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.resolve_report(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_reported_message(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.escalate_platform_admin_report(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.review_platform_escalation(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.follow_campus_member(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.leave_campus(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.grant_campus_moderator(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.revoke_campus_moderator(uuid, uuid) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.current_user_is_platform_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_active_campus_membership(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_campus_moderator(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.owns_post(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_view_profile(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_conversation_member(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_report_target(uuid, uuid, uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_campus_membership(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_campus_post(uuid, text, text, text, boolean, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cast_poll_vote(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_poll_results(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_post_vote_summary(uuid[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_conversation(uuid, uuid[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.send_message(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_report(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_reported_message(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.escalate_platform_admin_report(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_platform_escalation(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.follow_campus_member(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_campus(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.grant_campus_moderator(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revoke_campus_moderator(uuid, uuid) TO authenticated;
