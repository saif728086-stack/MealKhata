# Push notifications (FCM) — deploy steps

## What is already done

- App: `firebase_core` + `firebase_messaging` +
  `flutter_local_notifications`, package `com.rayhan.miladda`,
  Firebase project `mil-adda`, Android 13+ permission request,
  foreground/background display on channel `mil_adda_default`.
- Token: the app saves the classic FCM token to
  `profiles.fcm_token` on start, on token refresh, and again
  after login (`lib/core/push_notifications.dart`). The
  `fcm_token` column is live (added by migration 00013).
  Note: firebase_messaging 17's `register()`/`onRegistered`
  is deliberately NOT used — it throws on Android unless FID
  registration is enabled in the manifest, and it yields a
  Firebase Installation ID (FCM target `fid`), not the token
  stored in `fcm_token`.
- Server: `supabase/functions/send-push/index.ts` is ready.
  On a `mess_notifications` INSERT it pushes to
  `row.user_id` when set, otherwise to every active member of
  `row.mess_id` except `row.actor_id`, using title/body/kind
  from the row (legacy date/amount titles are sanitised), and
  clears dead tokens on FCM `UNREGISTERED`.
- Service-account JSON already exists locally at
  `~/workspace/mealkhata-secrets/firebase-service-account.json`
  (outside the repo, never commit it, never paste it in chat).

## What is NOT done yet (parent/Rayhan, needs dashboard/CLI)

Nothing below has been deployed. In-app feed works without
it; phone-shade push arrives only after all steps.

### 0. Run migration 00014 first

`supabase/migrations/20261228000014_offline_member_period_summary.sql`
section 5 replaces the notify trigger so new rows carry the
real kind/type, `actor_id`, and proper Bengali title/body.
Push works before it too (the function sanitises), but kinds
stay `notice` until it runs.

### 1. Set the Supabase secrets

CLI (from `~/workspace/mealkhata`, `<project-ref>` is the
subdomain of the Supabase project URL, visible in the
dashboard URL — do not guess it):

```bash
supabase link --project-ref <project-ref>
supabase secrets set \
  FIREBASE_SERVICE_ACCOUNT="$(cat ~/workspace/mealkhata-secrets/firebase-service-account.json)" \
  --project-ref <project-ref>
# Shared secret so only the webhook can call the function:
supabase secrets set WEBHOOK_SECRET="<generate a long random value>" \
  --project-ref <project-ref>
```

Dashboard alternative: Supabase dashboard → Edge Functions →
Secrets → add `FIREBASE_SERVICE_ACCOUNT` (value = whole JSON
file contents) and `WEBHOOK_SECRET`.

`SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are injected
by Supabase automatically; do not set them.

### 2. Deploy the function

CLI:

```bash
supabase functions deploy send-push --no-verify-jwt \
  --project-ref <project-ref>
```

`--no-verify-jwt` is required because Database Webhooks do
not send a user JWT; the `x-webhook-secret` header (step 3)
is the guard instead. Do not skip `WEBHOOK_SECRET` if the
function is deployed this way.

Dashboard alternative: Edge Functions → Deploy a new
function → name `send-push` → paste
`supabase/functions/send-push/index.ts` → deploy, and turn
off "Verify JWT" for the function.

### 3. Create the Database Webhook

Supabase dashboard → Database → Webhooks → Create a new hook:

- Name: `send-push-on-notification`
- Table: `public.mess_notifications`
- Events: INSERT only
- Type: HTTP Request, method POST
- URL: `https://<project-ref>.supabase.co/functions/v1/send-push`
- HTTP headers:
  - `Content-Type: application/json`
  - `x-webhook-secret: <same value as the WEBHOOK_SECRET secret>`
- Timeout: default (1000 ms may be tight for FCM fan-out;
  raise it if the dashboard allows)

### 4. Verify a token row exists

Install/open the latest app build, sign in, allow the
notification permission, then in the SQL editor:

```sql
select count(*) as profiles_with_token
from public.profiles
where fcm_token is not null and trim(fcm_token) <> '';
```

Expect at least 1. If 0: reopen the app while signed in
(token saves on start and after login) and check again.
Do not select/print the token values themselves.

### 5. Test push

Real path (preferred): as manager, add a deposit/bazar/meal
entry in a mess where another member has the app installed.
That member's phone should get the push within seconds; the
manager who added it should not (actor is excluded on
broadcast rows).

Direct row test (SQL editor; use a real mess id and your own
user id — this inserts a feed row too):

```sql
insert into public.mess_notifications
  (mess_id, user_id, type, kind, title, body)
values
  ('<mess-id>', '<your-user-id>', 'notice', 'notice',
   'টেস্ট নোটিফিকেশন', 'Push test — মিল আড্ডা');
```

Then check Edge Functions → `send-push` → Logs: expect
`{"sent":1,...}`. `{"skipped":"no tokens"}` means step 4 is
not satisfied; 401 means the webhook header and the
`WEBHOOK_SECRET` secret differ; 500 `secret not set` means
step 1 did not take.

## Security notes

- The service-account JSON can send push as the whole
  Firebase project. Keep it only in
  `~/workspace/mealkhata-secrets/` and in Supabase secrets;
  never commit, paste in chat, or put it in the app.
- If it ever leaks: Firebase console → Project settings →
  Service accounts → delete that key, generate a new one,
  redo step 1.
