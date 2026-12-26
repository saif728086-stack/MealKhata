# Supabase integration — মিল আড্ডা (Mil Adda)

Status: **connected in code**. Project URL and publishable key live in
`lib/core/config/supabase_config.dart` (publishable keys are public by
design; Row Level Security is the protection). They can be overridden
with `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.

Never put the service-role/secret key or database password in the app,
this repository, or chat.

## Manual setup (project owner, from phone)

1. Create the Supabase project (done 2026-12-27, region Auto, Free).
2. Run the migration: dashboard -> **SQL Editor** -> New query ->
   paste `supabase/migrations/20261227000001_mil_adda_foundation.sql`
   -> **Run**. It creates profiles/messes/mess_members/mess_invites,
   RLS policies, create/join RPCs, last-owner guard, profile trigger.
   Idempotent; safe to run again.
3. Auth redirect: dashboard -> **Authentication -> URL Configuration**
   -> add redirect URL `miladda://auth-callback`.
   (Android deep link is declared in AndroidManifest.xml.)
4. Email confirmation: dashboard -> **Authentication -> Providers ->
   Email**. Keep "Confirm email" ON for production; turning it OFF
   during early testing lets registration log in immediately.

## How it works

- Auth: `supabase_flutter` email/password, sign-up with `full_name`
  metadata, password reset, sign-out, persistent session; a signed-in
  user starts on the dashboard.
- Mess create/join: server RPCs `create_mess` / `join_mess`.
  Invite codes are generated and validated on the server, only ever
  grant the `member` role, and support status/expiry/max-uses.
- RLS default-deny on every table; members see only their mess data;
  invite codes visible only to owner/admin; last owner cannot be
  removed or demoted (trigger).
- Bengali error mapping in the repositories; mock repositories remain
  test-only.

## Remaining verification

- Run the migration on the live project (step 2 above).
- End-to-end on a real phone: register, confirm email if enabled,
  log in, create mess, see code, join from a second account,
  log out, log back in (session restoration).
