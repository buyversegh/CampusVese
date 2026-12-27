# CampusVese database preparation

## Status and scope

The migration in `migrations/20261226202500_initial_campusvese_schema.sql` is a **local proposal only**. It has not been applied to the hosted Supabase project. It creates no sample campuses, email domains, users, or memberships. Do not apply it until the Project Lead reviews and explicitly approves it.

The function-by-function security review, reconciled inventory, local validation results, and remaining test plan are in [`SECURITY_REVIEW.md`](./SECURITY_REVIEW.md).

The current React application still uses its existing browser `localStorage` prototype. This schema does not integrate Supabase into the frontend or change that behavior.

The complete migration was executed successfully against a clean, isolated local PostgreSQL 18.3 database. Runtime checks used a minimal local Supabase compatibility shim (`auth.users`, `auth.uid()`, and the `anon`, `authenticated`, and `service_role` roles), not the Supabase CLI or the hosted project. The Supabase CLI and Docker were unavailable locally, so actual Supabase Auth/GoTrue and signed-JWT integration could not be exercised. The SQL/Auth contract and focused RLS/authorization flows were validated locally; this does not certify the hosted Auth configuration or replace a full local Supabase integration run.

### Reconciled structural inventory

Inventory generated from the current migration and checked against PostgreSQL catalogs:

- 21 public tables; RLS enabled on all 21.
- 34 RLS policies.
- 30 public functions: 28 `SECURITY DEFINER` and 2 invoker trigger utilities.
- 18 non-internal triggers total (17 on public tables plus the Auth profile trigger on `auth.users`).
- 55 foreign keys, including 23 composite campus-aware foreign keys.
- 67 indexes (including indexes backing primary-key and unique constraints).
- 47 check constraints, 21 primary keys, and 16 unique constraints.

The prior inventory had 19 public/RLS-enabled tables, 32 policies, 27 functions (25 `SECURITY DEFINER`), and 17 triggers. This update adds `campus_moderator_role_events` and `platform_escalations`, their two platform-admin-only read policies, three definer functions (one audit trigger and two escalation RPCs), and one membership audit trigger. Three existing notification foreign keys were changed from single-column to composite campus-aware constraints; this hardens the relationships without increasing the FK count. The new tables add six more foreign keys, two explicit indexes, two primary keys, and one unique constraint.

Local runtime checks additionally covered notification campus integrity and null/delete behavior, moderator grant/revoke audit capture and write denial, platform-admin escalation and review, membership-role lifecycle, campus isolation, and message privacy. The exact test outcomes and limitations are in [`SECURITY_REVIEW.md`](./SECURITY_REVIEW.md).

## Architecture

- Supabase Auth remains the identity provider. `profiles.id` and private author/member fields reference `auth.users.id`; account email addresses are not copied into the public profile.
- Campuses own posts, polls, comments, follows, conversations, messages, reports, and moderation actions through `campus_id`.
- Composite foreign keys carry `(content_id, campus_id)` or `(campus_id, user_id)` across relationships to prevent cross-campus references.
- Campus email domains are exact, administrator-managed records. A domain must be active and verified before the membership RPC will accept it. There is no `.edu` suffix shortcut or wildcard matching.
- A verified domain may be associated with more than one campus record when a university has separate campus spaces; users select the campus they are joining.
- A user may hold memberships at multiple campuses. Feed and content queries must include the selected campus.
- `campus_memberships.role` supports campus moderators. For authenticated application clients, only `grant_campus_moderator` can assign moderator; `revoke_campus_moderator` and membership lifecycle logic can only reset/demote to `member`. Both role-management RPCs require a platform administrator, and granting requires an active membership in an active campus. Global platform administrator IDs are stored separately in `platform_admins`; app users cannot read or modify that table.
- Public content rows and private identity rows are separated. `posts` contains an `is_anonymous` flag but no author ID. `post_authors` retains the author link and applies its own RLS policy.
- Post up/down reactions use `post_votes`; poll selections use `poll_votes`. Vote totals are returned by aggregate RPCs rather than exposing voter identities.
- Conversations are modeled for direct and group chat. Message reads are limited to active participants. A moderator may inspect a reported message only through an RPC that records the access in `moderation_actions`.

### Tables

| Table | Purpose |
| --- | --- |
| `campuses` | Administrator-managed campus directory and lifecycle state |
| `campus_email_domains` | Exact verified email-domain allowlist for a campus |
| `profiles` | Public-facing nickname, display name, bio, discoverability, and push preference |
| `campus_memberships` | Per-campus eligibility, membership state, and member/moderator role |
| `platform_admins` | Protected global administrator assignments |
| `posts` | Campus feed content, category, course/context label, anonymity flag, and moderation state |
| `post_authors` | Private author-to-post association, including for anonymous posts |
| `post_votes` | One up/down reaction per user and post |
| `polls` | Optional poll associated with a post |
| `poll_options` | Ordered poll choices; two to four choices are enforced by the creation RPC |
| `poll_votes` | One current selection per user and poll |
| `comments` | Replies associated with a campus post |
| `follows` | Campus-scoped author relationships |
| `conversations` | Direct or group thread metadata |
| `conversation_members` | Conversation participation and per-user read cursor |
| `messages` | Participant-only message content and moderation state |
| `notifications` | Recipient-private alerts and read state |
| `reports` | Confidential reports for a post, comment, message, or member |
| `moderation_actions` | Moderator decisions and audited reported-message evidence access |
| `campus_moderator_role_events` | Trigger-generated history of campus moderator grants, revocations, and membership deactivation |
| `platform_escalations` | Campus-moderator concerns about platform administrators, visible to platform administrators |

`post_votes`, `post_authors`, and `platform_admins` are additional tables beyond the requested list because the current UI includes post up/down voting and anonymous publication, and the approved architecture needs a distinct global-admin assignment store. The two Stage 2B tables provide role-change audit history and a private platform-admin escalation queue.

## Authentication and campus verification

1. Supabase Auth creates the identity and sends the configured university email confirmation. Email confirmation settings, templates, redirects, and provider behavior are Supabase Auth configuration; SQL cannot configure them.
2. The auth-user trigger creates a minimal profile with a non-privileged default handle. User metadata may supply a display name only; it never grants membership or a role.
3. After sign-in, the client calls `request_campus_membership(campus_id)`. The function reads the authoritative email and `email_confirmed_at` from `auth.users`.
4. The function requires an exact match to an active, verified `campus_email_domains` record. An unconfirmed matching email creates a pending membership; a confirmed email may receive active membership. The user must call again after confirming email.
5. Suspended memberships cannot be reactivated through this RPC. `leave_campus` changes only the caller's active membership to `left`; an update trigger resets a moderator role on every active-to-inactive transition. Rejoining a `left` membership resets its role to `member`. Suspensions also reset the role. A platform administrator must explicitly call `grant_campus_moderator` to provision the role again; `revoke_campus_moderator` removes it. Moderator suspension is recorded through the moderation RPC.
6. Phone/SMS is intentionally absent from this stage.

The external verification process for adding a campus domain (institutional ownership proof, review, and renewal) still needs an operational policy. The database records the decision; it cannot establish that the institution owns a domain by itself.

The migration uses Supabase's existing `auth.users` and `auth.uid()` contract; it does not create or alter Supabase Auth roles or configuration. The profile trigger reads `raw_user_meta_data` only for a display name, while membership eligibility reads `email` and `email_confirmed_at` from `auth.users`. All user-facing functions use `auth.uid()` for identity and explicitly grant execution to `authenticated` as needed; no public-schema function is executable by `anon` or `PUBLIC`. Local tests manually supplied both legacy `request.jwt.claim.sub` and JSON `request.jwt.claims` settings to a compatibility `auth.uid()` shim. They did not verify real signed JWTs, GoTrue behavior, Supabase's authenticator role, hosted migration ownership, or actual project configuration.

## RLS policy matrix

All tables in `public` created by this migration have RLS enabled. The `anon` role receives no table privileges. The matrix describes `authenticated` access; service-role and database-owner access are privileged operational paths and must not be put in browser code.

| Table | Read policy | Write policy |
| --- | --- | --- |
| `campuses` | Authenticated users see active campuses; platform admins see all | Platform admins create/update; no client delete |
| `campus_email_domains` | Platform admins only | Platform admins manage; membership eligibility function reads allowlist |
| `profiles` | Owner, discoverable profiles in a shared active campus, or platform admin | Owner edits profile fields only |
| `campus_memberships` | Member sees own rows; campus moderators see their campus; platform admins see all | No direct client writes; membership request/leave RPCs control status; platform-admin-only grant/revoke RPCs control role |
| `platform_admins` | No `authenticated` table access | Provision only through trusted out-of-band administration |
| `posts` | Active campus members see published posts and their own posts; moderators/admins see their authorized scope | `create_campus_post` creates; author may edit category/title/body only |
| `post_authors` | Author, campus moderator, platform admin; other active members only for published non-anonymous posts | Created with post through `create_campus_post`; no direct client mutation |
| `post_votes` | User sees their own vote only | User inserts/changes/removes their vote on a published post in an active campus |
| `polls` | Active campus members; campus moderators and platform admins | Created only with post via `create_campus_post` |
| `poll_options` | Active campus members; campus moderators and platform admins | Created only with poll via `create_campus_post` |
| `poll_votes` | Voter sees their own selection only; aggregate counts via `get_poll_results` | `cast_poll_vote` checks membership, poll state, and option ownership |
| `comments` | Active campus members see published comments on published posts; moderators/admins can review their scope | Active member inserts; author edits/deletes own comment; moderation uses `resolve_report` |
| `follows` | Follower or followee in an active campus | `follow_campus_member` checks both memberships; follower deletes own relationship |
| `conversations` | Active participants only | `create_conversation` creates the thread and members |
| `conversation_members` | Active participants in that thread | `create_conversation` manages membership; each member can update only their read cursor |
| `messages` | Active participants see visible messages; moderators/admins do not get general chat access | `send_message` checks active conversation membership; no direct insert |
| `notifications` | Recipient only, including platform admins | Trusted triggers create; recipient updates read state only |
| `reports` | Reporter sees own report; campus moderators and platform admins see reports in their authorized scope | Active campus member submits; no direct update/delete |
| `moderation_actions` | Campus moderators in that campus and platform admins | Written only by the moderation and reported-evidence RPCs |
| `campus_moderator_role_events` | Platform administrators only | Inserted by membership trigger; no client insert/update/delete |
| `platform_escalations` | Platform administrators only | Created by checked escalation RPC; reviewed by platform-admin-only RPC |

The `SECURITY DEFINER` functions use a fixed `search_path`, revoke default public execution, grant execution only where required, and perform explicit identity/membership/role checks before privileged writes. This includes membership enrollment and exit, moderator provisioning/revocation, post/poll creation and voting, follow creation, conversation/message writes, report evidence reads, moderation decisions, moderator audit capture, and platform escalation/review. They are not substitutes for further local RLS testing.

## Anonymous posting and private messaging

An anonymous post's real author remains in `post_authors.author_id`, but that table has RLS separate from the public post. Ordinary campus members receive no identity row for an anonymous post. The author can see their own identity link; a campus moderator or platform admin can see it for ownership and moderation. The public post row has no author ID to accidentally expose via `select *`. Anonymous mode is fixed at creation; the client cannot toggle it later.

Messages are readable by current active conversation members only. A reported message is not made generally visible to moderators. `get_reported_message(report_id)` checks report scope and moderator/platform-admin authorization, returns the evidence, and writes a `view_report_evidence` audit action. Message notifications contain no message text.

## Moderator role audit and platform-admin escalation

### Moderator grant/revoke audit — implemented in the local proposal

`campus_moderator_role_events` records campus, target user UUID, nullable Auth actor, database login role, action (`granted`, `revoked`, or `membership_deactivated`), old/new role, and database timestamp. Its campus reference is restrictive; its target UUID intentionally has no membership/Auth FK so the history survives membership changes and account removal. The actor Auth FK becomes null if that account is removed; `actor_database_role` records the trusted database login principal for operator activity.

An `AFTER UPDATE` trigger writes an event whenever membership role changes, including the `BEFORE` trigger's moderator demotion on membership deactivation. Subject, campus, action, actor, and timestamp are derived by the database; no RPC accepts audit fields. Authenticated clients have no insert/update/delete grants. RLS permits reads only to platform admins. The platform-admin-guarded grant/revoke RPCs remain the only client-callable operations that assign moderator; lifecycle logic only resets/demotes. Local tests confirmed grant/revoke/deactivation events, actor attribution, direct write denial, and ordinary-member rejoin without restored privileges.

### Campus content moderation versus GraysonTech platform administration

Campus moderators make campus-scoped content decisions (for example, hide/remove a post or comment in their campus). Runtime testing confirmed a campus moderator can remove reported content authored by a platform administrator while remaining unable to warn or suspend that account. Content moderation does not change `platform_admins` or confer authority over platform-account status. Platform-wide warnings, suspensions, and platform-admin role changes belong to GraysonTech platform administrators through separately authorized operations.

`escalate_platform_admin_report(report_id, reason)` lets an active campus moderator submit a pending same-campus report when the reported user or the identified author/sender is currently in `platform_admins`. It stores the report/campus link, submitter, target administrator UUID, and reason; it does not copy report details or expose the target identity to the caller. `platform_escalations` has a composite report/campus FK and is readable only by platform admins. Moderators have no direct writes; the escalation RPC returns only its new ID. `review_platform_escalation()` lets platform admins resolve or dismiss a pending escalation and records reviewer/time/note. It does not resolve or modify the source report or grant campus moderators account-level authority.

Platform admins can review the linked report through the existing global reviewer policy. The escalation table does not grant access to unrelated campus reports or messages. The queue currently has no push/notification fan-out; platform admins must poll/query pending rows. Runtime tests confirmed a moderator can submit a qualifying concern, cannot read the global queue or alter an escalation, ordinary members are denied, cross-campus report IDs are denied, and a platform admin can review it. Campus moderators remain unable to warn or suspend platform-admin accounts, while campus-scoped content moderation remains separate.

## Constraints, indexes, and deletion behavior

- Campus IDs are carried through content relationships with composite foreign keys to prevent cross-campus joins and writes.
- Notification `post_id`, `comment_id`, and `conversation_id` use composite `(target_id, campus_id)` foreign keys. A check requires a campus whenever any campus-owned target is non-null. Selective `ON DELETE SET NULL (target_column)` preserves the campus and other nullable references when a target is deleted; notifications without a campus-owned target may keep `campus_id` null. PostgreSQL 15+ syntax is required for column-selective `SET NULL`; validate the target Supabase database version before deployment.
- Notification `recipient_id` and `actor_id` reference global Auth identities, not campus-owned rows, so they intentionally remain single-column Auth foreign keys. Campusless system/trending notifications with no post/comment/conversation target are also valid.
- Unique constraints prevent duplicate campus domains, memberships, follows, poll options, and user votes.
- Checks constrain categories, statuses, handles, domain syntax, content length, poll option positions, vote values, report targets, and moderation targets.
- Feed, category, comments, follows, membership, conversation, notification, report, and moderation lookup paths have supporting indexes.
- User-facing content uses soft moderation states (`hidden`/`removed`) where applicable. Campus rows are deactivated rather than deleted once referenced. Reports retain target references and use restrictive foreign keys.
- Account deletion and retention are not fully resolved: a membership or content item referenced by a report may prevent a hard `auth.users` deletion. A reviewed anonymization/retention workflow is required before implementing account deletion.

## Unresolved decisions and risks

1. Confirm domain proof/approval, alias handling, and whether institution subdomains are exact entries or require a separately designed suffix rule. Decide whether overlapping domains across campus records are valid.
2. Confirm global handle uniqueness, single-profile behavior across multiple campuses, and the selected-campus UX.
3. Define profile visibility and how a hidden profile should appear on a non-anonymous post.
4. Decide content retention/anonymization, report retention, account deletion, and campus removal behavior.
5. Define report appeal/restoration, escalation notification/response SLAs, audit/account retention, and moderation-note retention. The first migration can dismiss, hide/remove, warn, or suspend; it deliberately does not implement a general restore workflow.
6. The current chat UI is direct-message-only; this schema permits groups. Decide whether group threads are in scope for the first backend release.
7. Decide whether poll votes may be changed, how poll closure works, and whether totals are visible before voting.
8. Add rate limits, abuse quotas, and spam protections before public multi-user use. RLS does not stop a valid user from generating high request volume.
9. Validate that profile/user-generated text, reporting, moderation, and content retention satisfy the applicable privacy/legal requirements.

The current prototype is not a security boundary: login is simulated, route access is not role-gated, and all current data remains local to one browser. Frontend integration, loading/error handling, migration of any local data, and automated permission tests remain future work.

## Recommended implementation sequence

1. Project Lead reviews this document, the SQL migration, and the local validation report; resolve the remaining decisions above.
2. Before hosted approval, run the migration and focused RLS suite against a disposable local Supabase stack using its actual Auth schema, role inheritance, and JWT claims; expand coverage to remaining policies and real Auth sign-up behavior. This environment lacked both Docker and the Supabase CLI, so that validation remains outstanding.
3. Provision a platform administrator through a controlled operator procedure; add campuses/domains only after institutional domain verification.
4. Configure Supabase Auth email confirmation and redirects. Keep SMS deferred and never place a service-role key in a `VITE_` variable.
5. Implement sign-up/sign-in and the membership request flow, then test pending-to-active behavior with verified and unverified accounts.
6. Integrate frontend data access incrementally through the authorized table operations/RPCs, keeping the local prototype unchanged until the Project Lead approves migration.
7. Run security and mobile functional tests, set up rate limiting/monitoring/backups, and get explicit Project Lead approval before applying any migration to hosted Supabase.

No hosted database operation has been performed by this preparation task.
