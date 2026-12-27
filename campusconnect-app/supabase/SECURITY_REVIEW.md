# CampusVese migration security review

## Review scope and status

This document records the original independent review and the follow-up local remediation review of:

- `migrations/20261226202500_initial_campusvese_schema.sql`
- `README.md` in this directory

No hosted database was contacted and no hosted SQL was applied. The updated complete migration was executed against a clean, isolated local PostgreSQL 18.3 database after creating a minimal Auth compatibility shim. This stage changed only the local SQL migration and database documentation; no frontend code was changed. The local Supabase CLI and Docker were unavailable, so no actual Supabase Auth/GoTrue environment was started.

The current inventory is **21 public tables**, RLS on all 21, **34 policies**, **30 public functions (28 `SECURITY DEFINER`)**, **18 non-internal triggers** (17 in `public`, one on `auth.users`), **55 foreign keys (23 composite campus-aware)**, and **67 indexes**. PostgreSQL catalog checks found fixed `search_path` values on all 28 definer functions and no effective `PUBLIC`/`anon` execution on public-schema functions. The complete migration executed successfully, and the focused RLS, authorization, trigger, and constraint tests below passed.

### Inventory reconciliation

The prior Stage 2A inventory was **19 tables**, **19 RLS-enabled tables**, **32 policies**, **27 functions (25 `SECURITY DEFINER`)**, and **17 non-internal triggers**. Stage 2B adds two tables (`campus_moderator_role_events`, `platform_escalations`), two RLS policies, three definer functions (one role-audit trigger function and two escalation RPCs), and one public-table trigger. The total trigger inventory is now 18 when including the auth-schema profile trigger; public-schema triggers number 17.

The earlier **33-policy** inventory predates removal of `campus_memberships_admin_change_role` when direct authenticated `UPDATE(role)` was removed. The earlier **22-`SECURITY DEFINER`** inventory predates `leave_campus`, `grant_campus_moderator`, and `revoke_campus_moderator`; the prior 25 count was before the three Stage 2B functions. The three notification FKs were hardened in place, so they do not change the total count. Six new FKs come from the audit and escalation tables. Indexes rose from 62 to 67 (two explicit indexes plus backing indexes for the new PK/unique constraints); checks from 38 to 47; primary keys from 19 to 21; unique constraints from 15 to 16.

## Findings

| # | Severity | File | Lines | Finding | Confidence | Status |
|---|---|---|---|---|---|
| 1 | 🟡 MEDIUM | `migrations/20261226202500_initial_campusvese_schema.sql` | `resolve_report()` 1214-1379 | Originally, a campus moderator could warn or suspend a platform administrator who also had an ordinary campus membership. | 9/10 | Remediated locally; both warning and suspension denial passed local PostgreSQL runtime tests. |
| 2 | 🟡 MEDIUM | `migrations/20261226202500_initial_campusvese_schema.sql` | `request_campus_membership()` 745-820 | A `left` membership could become `pending` or `active` without resetting `role`, allowing former moderators to regain moderator permissions by rejoining. | 8/10 | Remediated locally; leave/rejoin and immediate revocation behavior passed local PostgreSQL runtime tests. |

The two historical findings remain remediated. No new exploitable vulnerability was identified in the Stage 2B additions. No policy-level cross-campus bypass, anonymous-author disclosure, or general moderator access to private messages was observed in the focused runtime tests. Remaining untested policy combinations and the missing actual Supabase Auth run are listed separately; this is not a full Supabase certification.

### Exact local remediations

1. `resolve_report()` now rejects `warn_member` and `suspend_member` when the resolved target appears in `platform_admins`, unless the actor is also a platform administrator. This guard is in the sole moderation action RPC; campus moderators have no direct membership status/role write privilege or policy. `platform_admins` remains inaccessible to authenticated table reads/writes.
2. `request_campus_membership()` now resets `role` to `member` when reactivating a `left` membership. A `BEFORE UPDATE OF status` trigger resets role on every `active` to non-active transition, including leaving and suspension. `leave_campus()` permits only the caller's own active membership to transition to `left`.
3. Direct authenticated `UPDATE(role)` privilege and the former `campus_memberships_admin_change_role` policy were removed. The new `grant_campus_moderator()` and `revoke_campus_moderator()` RPCs require `current_user_is_platform_admin()`. Granting additionally requires an active membership and active campus. Rejoining never invokes provisioning; only explicit grant can restore moderator role.
4. The reset trigger changes only current membership role/status; it does not delete or alter `moderation_actions`, preserving the audit trail.

## SECURITY DEFINER function audit

Every definer function below uses the listed fixed `search_path`. Function execution is revoked from `PUBLIC`, `anon`, and `authenticated` first; user-callable functions are then granted to `authenticated` individually. Trigger-only functions remain unavailable to application roles. `is_active_campus_member()` is an internal helper and has no authenticated grant.

| # | Function | Purpose | EXECUTE access | Authorization checks | Cross-campus exposure or modification | Permission conclusion |
|---|---|---|---|---|---|---|
| 1 | `handle_new_auth_user()` (497-522) | Create the initial profile after an Auth user is inserted. | Trigger/owner path only; revoked from `PUBLIC`, `anon`, and `authenticated`. | No caller check; derives profile ID only from trigger `NEW.id`. | Cannot select or modify another account; inserts one profile for the newly inserted Auth user. | Appropriate as an auth trigger, assuming only the intended trigger is attached to `auth.users`. |
| 2 | `current_user_is_platform_admin()` (523-537) | Check whether the JWT subject has a `platform_admins` row. | `authenticated` only. | Uses `auth.uid()`; no caller-supplied user ID. | Reads only the global admin assignment used for the caller; returns a boolean. | Appropriate; does not grant admin powers by itself. |
| 3 | `has_active_campus_membership(uuid)` (538-556) | Check the caller's active membership and campus state. | `authenticated` only. | Requires `auth.uid()`, matching campus, active membership, and active campus. | Only answers for the caller in the supplied campus; no other user's data. | Appropriate for RLS helpers. |
| 4 | `is_campus_moderator(uuid)` (557-576) | Check the caller's active moderator role in a campus. | `authenticated` only. | Requires caller ID, active campus, active membership, and moderator role. | Only evaluates the caller's role in the supplied campus. | Appropriate for moderator policies; role is checked from current database state. |
| 5 | `is_active_campus_member(uuid, uuid)` (577-595) | Check whether a specified user is active in a specified campus. | No application-role grant; internal definer helper. | The helper itself accepts an arbitrary user ID; callers that use it perform their own authorization. | It can inspect membership records across campuses internally, but returns only a boolean and is not directly executable by authenticated clients. | Appropriately restricted as an internal helper. Keep its lack of client `EXECUTE` privilege. |
| 6 | `owns_post(uuid)` (596-611) | Check whether the caller is the private author of a post. | `authenticated` only. | Requires `auth.uid()` and the matching `post_authors.author_id`. | Checks only the caller's own author relation; does not expose the author ID. | Appropriate for ownership policies. |
| 7 | `can_view_profile(uuid)` (612-641) | Check owner, shared-campus visibility, or platform-admin profile access. | `authenticated` only. | Requires caller identity; shared access requires both active memberships, active campus, and target discoverability. | Can return true across campuses only for a platform administrator; otherwise shared-campus membership is required. | Appropriate as a boolean visibility helper. |
| 8 | `is_conversation_member(uuid, uuid)` (642-666) | Check active, non-left participation in a conversation/campus pair. | `authenticated` only. | Requires matching conversation, campus, caller identity, active membership/campus, and `left_at IS NULL`. | Rejects mismatched campus IDs and only checks caller participation. | Appropriate for conversation RLS. |
| 9 | `can_report_target(uuid, uuid, uuid, uuid, uuid)` (667-722) | Validate that a report target is accessible and belongs to the supplied campus. | `authenticated` only. | Requires authenticated caller and active campus membership; checks published post/comment, participant-visible message, or active campus member. | Does not return target content; rejects a target from a different campus. | Appropriate; exposes only a target-eligibility boolean. |
| 10 | `follow_campus_member(uuid, uuid)` (723-744) | Create an idempotent campus-scoped follow. | `authenticated` only. | Requires authenticated caller, non-self target, and active membership for both users in the same campus. | Inserts only the supplied campus and caller/target pair after same-campus checks. | Appropriate; direct follow inserts are not granted. |
| 11 | `request_campus_membership(uuid)` (745-820) | Validate Auth email/domain and create or update the caller's membership. | `authenticated` only. | Reads `auth.users` for `auth.uid()`; requires selected active campus and active verified exact domain; only a confirmed email may activate. Suspended status is preserved; `left` membership rejoin resets role to `member`. | Reads the caller's own email and changes only the caller's membership in the selected campus. | Appropriate after role reset; client-supplied role is not accepted. |
| 12 | `create_campus_post(uuid,text,text,text,boolean,text[])` (898-979) | Create a post, private author link, and optional poll/options. | `authenticated` only. | Requires active caller membership; validates category, title/body, and 2-4 distinct poll options; author is always `auth.uid()`. | Creates rows only in the supplied campus after caller membership validation. | Appropriate; post and poll writes are not directly granted. |
| 13 | `cast_poll_vote(uuid,uuid)` (980-1032) | Cast or change the caller's poll selection. | `authenticated` only. | Requires authentication, active membership, published post, open poll, and option belonging to that poll and campus. | Uses the poll's campus and caller ID; rejects cross-poll/cross-campus option IDs. | Appropriate for one current vote per user/poll. |
| 14 | `get_poll_results(uuid)` (1033-1080) | Return option counts and total count. | `authenticated` only. | Requires caller membership in the poll campus and a published post. | Aggregates only the selected poll's options; reveals totals, not voter IDs. | Appropriate for campus-visible aggregate results. |
| 15 | `get_post_vote_summary(uuid[])` (1081-1118) | Return up/down totals and the caller's own vote for a bounded set of posts. | `authenticated` only. | Requires authentication; accepts 1-100 IDs; filters to published posts where the caller has active membership. | May return aggregates for the caller's authorized campuses only; does not expose other voters. | Appropriate for feed totals and personal vote state. |
| 16 | `create_conversation(uuid,uuid[])` (1119-1175) | Create a direct/group conversation and its initial memberships. | `authenticated` only. | Requires caller active membership; validates 1-49 distinct other IDs, excludes the caller from that array, and verifies all participants active in the same campus. | Inserts one campus-bound conversation and membership rows only for the checked participants. | Appropriate; no direct conversation/member inserts are granted. |
| 17 | `send_message(uuid,text)` (1176-1213) | Send a message to an existing conversation. | `authenticated` only. | Requires authenticated active conversation membership; validates body; sender is `auth.uid()`. | Inserts only into the conversation's campus after participant validation. | Appropriate; direct message inserts are not granted. |
| 18 | `resolve_report(uuid,text,text)` (1214-1379) | Resolve a report and apply a supported moderation action. | `authenticated` only. | Requires pending report and platform-admin status or active moderator status in the report campus; validates action/target; protects self-action, campus-moderator targets, and platform-admin targets unless the actor is a platform admin. | Campus moderator actions are limited to the report campus. Platform administrators intentionally have global scope. | Local runtime tests confirmed the platform-admin warning/suspension guard and ordinary-member warning path. |
| 19 | `get_reported_message(uuid)` (1380-1425) | Return pending reported-message evidence and audit the read. | `authenticated` only. | Requires pending message report and platform-admin or active campus-moderator authorization; checks report/message campus and inserts a `view_report_evidence` action. | May expose the reported message to a reviewer across campus only for a matching pending report; this is intentional and audited. | Appropriate and more restrictive than general message-table reads. |
| 20 | `create_notifications_for_comment()` (1542-1571) | Notify the post author after a published comment. | Trigger/owner path only; revoked from application roles. | Trigger row determines the comment; excludes self-notifications. | Uses the comment's post/campus relation and writes only the author's notification. | Appropriate as a trigger; depends on the composite post/campus FK. |
| 21 | `create_notifications_for_follow()` (1572-1590) | Notify the followee after a follow insert. | Trigger/owner path only; revoked from application roles. | Trigger row provides the followee, actor, and campus. | Writes only to the followee from the inserted campus-scoped follow. | Appropriate; ordinary users cannot insert follow rows directly. |
| 22 | `after_message_insert()` (1591-1624) | Update conversation recency and notify active, non-left participants. | Trigger/owner path only; revoked from application roles. | Trigger row determines conversation/campus/sender; recipient membership and active state are checked. | Updates only the exact conversation/campus pair; notifies active participants and does not include message body. | Appropriate as a trigger; no general notification write is granted. |
| 23 | `leave_campus(uuid)` (821-843) | Let a member leave their own campus. | `authenticated` only. | Requires `auth.uid()` and updates only that user's active membership; otherwise raises an exception. | Cannot affect another user or another membership; status update invokes role-reset trigger. | Appropriate; no direct membership status update is granted. |
| 24 | `grant_campus_moderator(uuid,uuid)` (844-872) | Explicitly provision campus moderator role. | `authenticated` only. | Requires authenticated platform administrator, active target membership, and active campus; caller cannot supply a role value. | Updates only the requested active membership in the requested campus. | Appropriate trusted provisioning path; moderator and ordinary member calls fail the platform-admin check. |
| 25 | `revoke_campus_moderator(uuid,uuid)` (873-897) | Revoke campus moderator role. | `authenticated` only. | Requires authenticated platform administrator; sets role to `member` for the specified membership. | Updates only the specified campus/user row. | Appropriate; no direct client role write is granted. |
| 26 | `record_campus_moderator_role_event()` (453-496) | Audit a membership role change. | Trigger path only; revoked from `PUBLIC`, `anon`, and `authenticated`. | Derives campus/subject/old-new roles from trigger rows and Auth actor from `auth.uid()`; records `session_user` as database principal. | Writes only the event for the changed membership; client cannot invoke it directly. | Appropriate trigger-only definer function; event table denies client writes. |
| 27 | `escalate_platform_admin_report(uuid,text)` (1426-1498) | Submit a campus concern to the platform-admin queue. | `authenticated` only. | Requires `auth.uid()`, non-empty bounded reason, pending report, active moderator in report campus, and target identity currently in `platform_admins`. | Reads the report's target identity internally, inserts one report/campus-bound escalation, returns only the new ID. | Appropriate; caller gets no unrelated campus data or target identity. |
| 28 | `review_platform_escalation(uuid,text,text)` (1499-1541) | Resolve or dismiss a pending escalation. | `authenticated` only. | Requires `auth.uid()` and current platform-admin assignment; accepts only `resolved`/`dismissed`; records reviewer/time and bounded note. | Platform admins intentionally have global review scope; update is restricted to the specified pending escalation. | Appropriate; ordinary members and campus moderators cannot review. |

`set_updated_at()` and `reset_role_on_membership_deactivation()` are trigger utilities, not `SECURITY DEFINER`; both use `pg_catalog` search paths and are not executable by application roles. The reset trigger fires before status updates and only rewrites `role` when an active membership becomes inactive. The new role-event function has a fixed `pg_catalog, public, auth` search path and no application `EXECUTE` grant.

## RLS policy audit

All policies target `authenticated`; no `anon` table grants are present. For each policy, `USING` constrains existing rows and `WITH CHECK` constrains inserted or updated rows. “None” means that clause does not apply to that command.

| # | Policy | Command | `USING` | `WITH CHECK` | Review conclusion |
|---|---|---|---|---|---|
| 1 | `campuses_read_active` | SELECT | Active campus or platform admin | None | Active-campus directory only; global visibility is intentional for platform admins. |
| 2 | `campuses_admin_insert` | INSERT | None | Platform admin | Prevents campus creation by ordinary users. |
| 3 | `campuses_admin_update` | UPDATE | Platform admin | Platform admin | Prevents campus changes by ordinary users. |
| 4 | `campus_email_domains_admin_all` | ALL | Platform admin | Platform admin | Domain allowlist and verification state are admin-only. |
| 5 | `profiles_read_visible` | SELECT | `can_view_profile(id)` | None | Owner, platform admin, or discoverable profile in a shared active campus; hidden profiles remain private to others. |
| 6 | `profiles_update_self` | UPDATE | `id = auth.uid()` | `id = auth.uid()` | Users cannot update another profile; column grants limit editable fields. |
| 7 | `campus_memberships_read_own_or_authorized` | SELECT | Own user, campus moderator, or platform admin | None | Membership data is limited to the user, the moderator's campus, or global admin. |
| 8 | `posts_read_campus` | SELECT | Active member and published/own post, or campus moderator, or platform admin | None | Campus content is isolated; ordinary rows contain no author ID. |
| 9 | `posts_update_own_published` | UPDATE | Published post, active membership, and owner | Active membership and owner | Own post edits only; grants exclude campus, status, and author identity. |
| 10 | `post_authors_read_authorized` | SELECT | Author, moderator, platform admin, or active campus member on published non-anonymous post | None | Anonymous author association is hidden from ordinary campus members. |
| 11 | `post_votes_read_own` | SELECT | Own voter ID and active campus membership | None | Voter can read only their own row. |
| 12 | `post_votes_insert_own` | INSERT | None | Own voter, active membership, published matching-campus post | Prevents vote spoofing and campus mismatch. |
| 13 | `post_votes_update_own` | UPDATE | Own vote and active membership | Own vote, active membership, published matching-campus post | Prevents modifying another user's vote or moving it across campuses. |
| 14 | `post_votes_delete_own` | DELETE | Own vote and active membership | None | Own vote only. |
| 15 | `polls_read_campus` | SELECT | Active member with published post, moderator, or platform admin | None | Campus and post publication are checked. |
| 16 | `poll_options_read_campus` | SELECT | Active member with published poll/post, moderator, or platform admin | None | Option read is tied to a visible poll and campus. |
| 17 | `poll_votes_read_own` | SELECT | Own voter, active membership, published matching-campus poll/post | None | Does not reveal other voters. |
| 18 | `comments_read_campus` | SELECT | Active member with published comment/post, moderator, or platform admin | None | Campus and publication status are scoped. |
| 19 | `comments_insert_campus` | INSERT | None | Own author, published status, active membership, published matching-campus post | Prevents author spoofing and cross-campus comment/post association. |
| 20 | `comments_update_own` | UPDATE | Own published comment and active membership | Own author and active membership | Only `body` is granted. `WITH CHECK` does not repeat the parent-post publication test, but the row's post/campus/status columns cannot be changed through this grant. |
| 21 | `comments_delete_own` | DELETE | Own author and active membership | None | Own comment deletion only. |
| 22 | `follows_read_related` | SELECT | Caller is follower or followee and active in campus | None | No unrelated follow graph exposure. |
| 23 | `follows_delete_self` | DELETE | Caller is follower and active in campus | None | Followee cannot delete another user's follow action; creation is via checked RPC. |
| 24 | `conversations_read_members` | SELECT | `is_conversation_member(id,campus_id)` | None | Active participants only. |
| 25 | `conversation_members_read_members` | SELECT | `is_conversation_member(conversation_id,campus_id)` | None | Roster visible only to active participants. |
| 26 | `conversation_members_update_last_read` | UPDATE | Own non-left member row and active membership | Same | Only `last_read_at` is granted; no identity or campus reassignment. |
| 27 | `messages_read_participants_only` | SELECT | Visible status and active conversation membership | None | No general moderator/platform-admin message read; reported evidence uses the audited RPC. |
| 28 | `notifications_read_recipient` | SELECT | `recipient_id = auth.uid()` | None | Recipient-private. |
| 29 | `notifications_update_read_state` | UPDATE | Own recipient | Own recipient | Column grants limit writes to read state/time. |
| 30 | `reports_read_reporter_or_reviewers` | SELECT | Reporter, campus moderator, or platform admin | None | Confidential to submitter and authorized reviewers. |
| 31 | `reports_insert_own` | INSERT | None | Own reporter ID, pending status, no reviewer/time, valid same-campus target | Direct report resolution is unavailable; target helper enforces visibility and campus. |
| 32 | `moderation_actions_read_reviewers` | SELECT | Campus moderator or platform admin | None | Audit records are not visible to ordinary members or report submitters. |
| 33 | `campus_moderator_role_events_read_platform_admins` | SELECT | Platform admin | None | Role audit is private to global administrators; no client write policy exists. |
| 34 | `platform_escalations_read_platform_admins` | SELECT | Platform admin | None | Only platform admins can read the queue; writes occur only through checked definer RPCs. |

The former `campus_memberships_admin_change_role` policy was removed together with authenticated `UPDATE(role)` privilege. No current policy grants writes to `campus_memberships`; the reviewed security-definer RPCs mediate status and role changes. PostgreSQL catalog inspection confirmed all 34 current policies were created.

## Local PostgreSQL validation and runtime authorization tests

The migration was applied with `psql` 18.3 to a clean database in a disposable local PostgreSQL 18.3 cluster bound only to `127.0.0.1`. The cluster used the installed PostgreSQL binaries; the existing PostgreSQL service on port 5432 was not used. Docker and the Supabase CLI were unavailable. A minimal local compatibility bootstrap supplied `auth.users`, `auth.uid()`, and `anon`, `authenticated`, and `service_role`; requests were simulated by `SET ROLE authenticated` and manually set claim values. This validates PostgreSQL execution and the exercised database policies/functions, but is not a full Supabase Auth/JWT runtime.

The migration completed with `ON_ERROR_STOP=1` without syntax or dependency errors. Catalog verification returned 21/21 tables RLS-enabled, 28/28 SECURITY DEFINER functions with configured `search_path`, 22 functions executable by `authenticated`, and zero public-schema functions executable by `anon` or `PUBLIC`. It found 34 policies, 55 foreign keys (23 composite), 67 indexes, 47 CHECK constraints, 21 primary keys, 16 unique constraints, 17 public triggers, and one additional trigger on `auth.users`.

The following focused authorization cases passed on the isolated database. Fixtures and committed test mutations existed only in the disposable validation cluster; the cluster is stopped and removed after validation.

| Scenario | Expected result | Actual local PostgreSQL result | Status |
|---|---|---|---|
| A. Active campus moderator acts on an ordinary member in the same campus | Allowed for a valid pending report. | `resolve_report()` completed a warning and created the expected `moderation_actions` row. | **PASS** |
| B. Active campus moderator attempts to warn or suspend a platform administrator | Both account actions denied; target membership remains active. | Both calls raised the expected platform-admin guard error; membership status was unchanged. | **PASS** |
| C. Ordinary member attempts a moderator action or role escalation | Direct role update, moderator RPC, and report resolution denied. | Direct UPDATE returned insufficient privilege; role grant and moderation RPCs raised the expected authorization errors. A forged role claim did not change `is_campus_moderator()`. | **PASS** |
| D. Former moderator leaves and rejoins as an ordinary member | Role resets on departure and remains `member` after rejoining. | `leave_campus()` set `left`/`member`; `request_campus_membership()` reactivated as `active`/`member`. | **PASS** |
| E. Rejoined ordinary member attempts former moderator privileges | Denied until trusted re-provisioning. | `is_campus_moderator()` returned false; self-provisioning was denied. | **PASS** |
| F. Rejoined member receives moderator role after explicit trusted provisioning | Platform-admin grant succeeds for an active membership; role becomes effective. | `grant_campus_moderator()` succeeded for the platform administrator; database role and authorization predicate changed as expected. | **PASS** |
| G. Revoked moderator attempts an action with the same existing session identity | Denied on the next database authorization check. | `revoke_campus_moderator()` demoted the row; `is_campus_moderator()` returned false without changing the session identity. | **PASS** |
| Campus moderator attempts to change a platform administrator's global privilege | Denied through table and function paths. | Direct `platform_admins` read/update denied; no client-callable platform-admin assignment function exists. | **PASS** |

### Stage 2B notification, audit, escalation, and Auth-contract tests

| Test | Expected | Actual | Result |
|---|---|---|---|
| Notification references a post/comment/conversation from another campus | Reject each mismatch. | All three composite FKs raised `foreign_key_violation`. | **PASS** |
| Notification has a campus-owned target but null `campus_id` | Reject the incomplete reference. | The target/campus check raised `check_violation`. | **PASS** |
| Notification has no target and null campus, or its target is deleted | Permit valid null references; null only the deleted target and retain campus. | Null/global notification inserted; deleting post, comment, or conversation nulled the matching FK only and preserved `campus_id`. | **PASS** |
| Platform admin grants/revokes moderator | Capture affected campus/user, actor, old/new role, action, and timestamp. | Trigger recorded `granted` and `revoked` rows with the platform-admin Auth ID. | **PASS** |
| Membership deactivation and rejoin | Record deactivation; rejoin as ordinary member; preserve events. | Leave emitted `membership_deactivated`; verified-domain rejoin returned `active`/`member`; all prior role-event rows remained. | **PASS** |
| Revoked moderator with same Auth identity attempts authority | Deny immediately without needing a new identity/session. | `is_campus_moderator()` returned false after revocation. | **PASS** |
| Member/moderator directly inserts, updates, or deletes role-audit rows | Deny all client changes; restrict reads to platform admins. | `authenticated` DML failed with insufficient privilege; member/moderator SELECT returned zero rows; platform-admin actor saw the captured records. | **PASS** |
| Campus moderator escalates a pending report involving a platform admin in their campus | Allow via checked RPC; do not expose global queue or unrelated data. | RPC created a report/campus-bound row and returned only its ID; moderator could not read the queue or mutate the escalation. | **PASS** |
| Anonymous platform-admin-authored post is escalated | Resolve author privately for eligibility; do not disclose target identity to campus moderator. | Escalation succeeded; moderator's SELECT returned zero escalation rows; platform-admin review record retained the target UUID. | **PASS** |
| Ordinary member or moderator escalates an unrelated campus report | Deny. | Ordinary member failed the moderator check; Campus A moderator was denied the Campus B report. | **PASS** |
| Campus moderator warns/suspends platform administrator | Deny account actions. | Both `resolve_report()` calls raised the platform-admin guard error; source report and target membership remained unchanged. | **PASS** |
| Platform admin reviews escalation | Allow and record reviewer/time/status without altering source report. | Review RPC marked the escalation resolved with reviewer/time; source report remained pending. | **PASS** |
| Existing messaging protections and notification privacy | Only participants read/send; notification does not contain message body. | Moderator nonparticipant and other-campus member read zero messages; participant read the message; send by nonparticipant was denied; generated notification contained only fixed generic text. | **PASS** |
| Auth identity extraction and profile trigger under compatibility shim | Resolve Auth user and create profile from `auth.users`. | Auth insert trigger created profiles; shim resolved both manually supplied legacy `request.jwt.claim.sub` and JSON `request.jwt.claims`. | **PASS (shim only)** |

### Supabase Auth compatibility report

- **Static compatibility:** The migration references existing `auth.users(id)` and its `email`, `email_confirmed_at`, and `raw_user_meta_data` columns; it does not create Auth roles or alter Auth settings. The profile trigger reads metadata only for display name. Membership eligibility reads the current user's email and confirmation timestamp from `auth.users`. Policies and caller-bound RPCs use `auth.uid()`; role decisions use database records, not user-editable JWT role metadata.
- **Local contract tests:** The minimal shim included the expected Auth fields, `auth.uid()`, `anon`, `authenticated`, and `service_role` (with BYPASSRLS on the service role). The auth-user profile trigger, verified membership rejoin, manually supplied claims, function ACLs, RLS-as-`authenticated`, and checked function authorization ran on PostgreSQL 18.3. All 28 definer functions had fixed search paths; 22 had authenticated execution, none had anon/PUBLIC execution.
- **Not verified against real Supabase:** Docker and the Supabase CLI were unavailable. No local GoTrue/Auth API, actual `auth.users` definition/trigger privileges, signed token validation, PostgREST connection-role inheritance, actual role claims, service-role default grants, or Supabase migration owner was exercised. The database migration must not be described as fully Supabase Auth compatible until those checks pass on a disposable local Supabase stack. `ON DELETE SET NULL (target_column)` requires PostgreSQL 15+; confirm the target project's database version.

## Remaining risks and scope

- Additional runtime checks passed: reciprocal Campus A/B isolation; anonymous author visibility (ordinary reader denied, author and authorized moderator allowed); participant message access and nonparticipant/moderator/other-campus denial; scoped `get_reported_message()` return with `view_report_evidence` audit; profile/report/notification isolation; poll create/vote/results and cross-campus/direct-vote denial; and key unique, CHECK, and composite-FK rejection cases.
- Trigger checks passed for Auth profile creation, shared `updated_at`, membership deactivation role reset and audit, comment/follow/message notifications, conversation last-message update, and no message-body disclosure in notifications. The catalog contains 17 public triggers plus the profile trigger on `auth.users`.
- A campus moderator **can** hide/remove platform-admin-authored content within the moderator's campus. This passed a runtime test and is content-level moderation, not account suspension or control of `platform_admins`. Decide whether that content policy is intended; any platform-account concern should be escalated to GraysonTech platform administrators.
- Moderator grant/revoke events are now recorded in the separate append-only-to-clients role-event table. Authenticated users cannot mutate them; database owners remain a trusted boundary. Actor Auth IDs become null if the referenced account is deleted, while the database login role and target UUID are retained.
- Escalations are queued for platform-admin polling; no push notification or response SLA exists. `reported_admin_id` is retained as a UUID without an Auth FK to preserve the subject if the account is removed.
- Not exercised: full local Supabase Auth/JWT behavior, every predicate/command combination for all 34 policies, concurrency/race behavior, account deletion/retention, every individual check constraint, or migration ownership/trigger privileges on hosted Supabase. These require additional local Supabase/runtime review; hosted access remains prohibited.

### Moderator role-event audit — implemented locally

The migration adds `campus_moderator_role_events` with campus, affected user UUID, nullable Auth actor, database login role, action (`granted`, `revoked`, or `membership_deactivated`), old/new role, and creation timestamp. A membership `AFTER UPDATE` trigger records every actual role change, including the demotion performed by the membership-deactivation trigger. It derives subject/campus/action from `OLD` and `NEW`, actor from `auth.uid()`, and database principal from `session_user`; no client parameter can fabricate these values.

The target UUID has no membership/Auth FK so events survive membership and account deletion. The actor Auth FK uses `ON DELETE SET NULL`; the captured target UUID and database principal remain. The campus FK is restrictive. Authenticated roles receive no insert/update/delete privileges, and the sole SELECT policy is platform-admin-only. The definer trigger function has a fixed path and no application `EXECUTE` grant. Local PostgreSQL tests verified platform-admin grants/revocations, self-leave deactivation, role reset, ordinary rejoin, immediate authority loss in the same Auth identity, and denied audit DML by an authenticated moderator. Database owners remain a trusted boundary and can alter schema/records outside normal application access.

### Platform-admin content review versus account administration

The local runtime test confirmed the intended separation: a campus moderator can remove reported content authored by a platform administrator within that campus, while warning/suspending the platform-admin account and editing `platform_admins` are denied. Content moderation remains campus-scoped; account status and global privileges remain GraysonTech platform-admin responsibilities. `escalate_platform_admin_report()` now lets an active moderator submit a pending same-campus report only if its identified target is currently a platform admin. It stores a reference to the existing report/campus, the submitting moderator, target UUID, and bounded reason; the function returns only the escalation ID. The private queue is readable only by platform admins, and `review_platform_escalation()` records a platform-admin reviewer, decision, time, and note. Campus moderators cannot insert, modify, read the queue, or review escalations. The source report remains unchanged. This workflow does not notify platform admins; a queue notification/SLA remains an operational decision.

## SQL, dependency, FK, and trigger review

### PostgreSQL syntax and execution assumptions

- **Validated:** The complete migration parsed and executed cleanly on PostgreSQL 18.3 from a clean database using `psql` with `ON_ERROR_STOP=1`.
- The isolated bootstrap supplied the required `auth.users` shape and `auth.uid()` compatibility function. It confirms the migration syntax and trigger logic against that contract; it does not prove the actual hosted Supabase Auth schema or permissions.
- `auth_user_profile_created` successfully attached to the local `auth.users` shim and inserted profiles. Hosted migration ownership/privileges for attaching a trigger to Supabase's `auth.users` remain unverified.
- `pg_catalog.gen_random_uuid()`, `pg_catalog.num_nonnulls()`, `WITH ORDINALITY`, aggregate `FILTER`, the membership upsert, and composite FKs all executed successfully on PostgreSQL 18.3. Compatibility with the exact PostgreSQL version used by the target Supabase project remains to be confirmed.
- There is no explicit `BEGIN`/`COMMIT` or rollback migration. Confirm the selected migration runner's transaction behavior; a statement failure in a non-transactional runner could leave a partial schema.

### Dependency ordering

The clean PostgreSQL run confirmed dependency ordering: base tables and their unique keys precede referencing tables; functions follow the tables they query; trigger functions precede trigger declarations; the role-reset function precedes its membership trigger. The auth schema is the only external schema dependency in the migration.

### Foreign-key and trigger observations

- Composite campus FKs exist for posts, post authors, poll/options/votes, comments, messages, reports, and moderation targets. The relevant referenced composite unique keys are present.
- `notifications.post_id`, `comment_id`, and `conversation_id` now use campus-composite FKs. A check requires non-null campus context when any campus-owned target is set. Selective `ON DELETE SET NULL (target_column)` preserves `campus_id` and other references when a target is deleted; no-target/global notifications can continue to have null campus. Cross-campus target mismatches, including null campus with a non-null target, were rejected in runtime tests. These selective column actions require PostgreSQL 15+.
- Notification `recipient_id` and `actor_id` intentionally reference global `auth.users` identities, not campus-owned entities, so campus-composite constraints do not apply. Campusless system/trending notifications with no campus-owned target remain valid.
- Reports and moderation actions use `ON DELETE RESTRICT`; deleting a referenced target, membership, report, or account can fail. The account deletion/retention procedure is unresolved.
- Deleting an account can null author/sender references or cascade memberships/content relationships; this may prevent later moderator action from identifying the actor. Define retention/anonymization behavior before production.
- Runtime trigger checks passed for auth profile creation, membership role reset and event capture, notification generation, conversation last-message updates, and the shared updated-at function. Metadata-length, collision behavior, and trigger-failure rollback cases still need dedicated tests.
- No circular foreign-key dependency was identified.

## Additional local PostgreSQL/Supabase validation plan

The migration execution and focused runtime cases above are complete. Before hosted approval, run the remaining checks against an isolated local Supabase stack using its actual Auth API, schema, role inheritance, and JWT implementation. Do not link a hosted project or use hosted credentials.

### 1. Local migration execution

1. Re-run the clean migration using the local Supabase stack and record its PostgreSQL/CLI versions.
2. Verify the migration owner has the actual privilege required to create the `auth.users` trigger.
3. Confirm clean re-application behavior using the migration runner and test from a fresh local project.

### 2. Schema, RLS, function ACL, and trigger catalog checks

Verify:

- Repeat catalog checks for 21 tables/21 RLS-enabled tables, 34 policies, 28 fixed-path definer functions, 18 total triggers (17 public plus `auth.users`), function ACLs, grants, 55 foreign keys (23 composite), and 67 indexes.
- Inspect each policy's `USING`/`WITH CHECK` against Supabase's real role/JWT context and ensure no table access is accidentally granted to `anon`.
- Verify all 23 composite campus-aware foreign keys and test every relationship category, not only the notification/message relationships exercised here.

### 3. Local test identities and campus fixture

Create local-only fixtures:

- Campus A and Campus B, both active.
- A verified exact email domain for each campus; also test a shared domain assigned to two campus records.
- Confirmed and unconfirmed users for each domain, plus an unrelated `.edu` user.
- A normal member, campus moderator, and platform administrator. Include a platform administrator with an ordinary campus membership and a former moderator whose membership is `left`.

### 4. Remaining authorization and isolation matrix

Test as `anon`, ordinary Campus A member, Campus A moderator, Campus B member, platform administrator, suspended member, unconfirmed user, and conversation nonparticipant:

- Campus A members cannot read/insert/update Campus B content, votes, comments, follow links, reports, or conversations by changing IDs or `campus_id`.
- A verified email on an exact active domain can become active; an unverified matching email remains pending; `.edu` alone and unrelated domains are denied; disabled/unverified domain records cannot activate membership.
- An ordinary member cannot directly change membership `status` or `role`; no authenticated UPDATE grant or membership UPDATE policy exists. Only the platform-admin-guarded moderator grant/revoke RPCs change `role`.
- Test active moderator actions against an ordinary target (allowed for a valid pending report), active moderator warning/suspension against a platform-admin target (denied), and ordinary member moderator actions (denied).
- Test former moderator leave/rejoin and old-session revocation; status transition and rejoin must reset role to `member`, and `is_campus_moderator()` must deny until explicit trusted provisioning.
- Test that a platform-admin target cannot be warned/suspended by a campus moderator and that a campus moderator cannot access or change `platform_admins`.
- Ordinary users see no `post_authors` row for an anonymous post, including direct lookup by its post ID. The author sees their own row; an authorized campus moderator can access their campus's identity; an unrelated campus member cannot.
- Profiles are readable by the owner and by allowed discoverable profiles in a shared active campus; hidden profiles are denied to other members.
- A user can read only their own post-vote and poll-vote rows. Aggregate RPCs reveal counts only for authorized posts/polls. Duplicate votes and invalid/cross-poll options are rejected.
- A user cannot create a post, poll, vote, or follow in another campus; poll creation enforces two through four distinct options.
- Conversation creation rejects inactive/cross-campus/nonexistent members and caller duplication. Nonparticipants cannot read conversations, rosters, or messages, nor invoke `send_message`.
- Campus moderators cannot directly read arbitrary messages. A pending reported message can be returned through `get_reported_message()` only to an authorized reviewer, and each read produces an audit action.
- Reporters can read only their own report; unrelated members cannot read it. Same-campus moderators and platform admins see only their authorized review scope. Reports cannot target a hidden/unpublished item unavailable to the reporter or a different campus.
- A moderator can resolve only same-campus reports. Test dismissal, post/comment/message removal, warning, and suspension. Test self-action, another moderator, and platform-admin target behavior; a campus moderator must be denied when the target is a platform admin, while a platform admin remains authorized under the current policy.
- Verify warnings/suspensions against platform-admin targets are blocked only for campus moderators; content review/removal remains within the existing campus moderation policy and is not prohibited by the current requirement.
- Trigger-generated notifications go only to the relevant recipient and contain no message body; recipients cannot read or modify another user's notifications.

### 5. Deletion, error, and concurrency cases

- Confirm restrictive report FKs block destructive target deletion and verify expected behavior for account deletion/anonymization.
- Check that a failed `create_campus_post()` leaves no partial post, author, poll, or option rows.
- Race two membership requests and two poll votes; uniqueness and transaction behavior must remain correct.
- Verify trigger failures fail the originating write explicitly rather than producing a success-shaped response.

### 6. Go/no-go

Only after clean local execution, RLS tests, function-ACL review, and resolution or explicit acceptance of remaining concerns should the Project Lead consider hosted migration. Hosted application remains a separate action requiring explicit approval.

## Files and change state

- Migration: `migrations/20261226202500_initial_campusvese_schema.sql` (updated locally with notification composite FKs, moderator role-event audit, and platform-admin escalation/review).
- Architecture and policy document: `README.md` in this directory.
- This review: `SECURITY_REVIEW.md`.
- Both original medium findings remain remediated. Stage 2B additions passed the focused local PostgreSQL tests documented above. The migration remains unapplied to hosted Supabase. No frontend code was changed and no commit was made.
