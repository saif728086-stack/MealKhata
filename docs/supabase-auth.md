# Supabase authentication — future integration

Status: **pending**. The auth screens, validation, controller and
repository interface are implemented, but no real backend is
connected yet. `SupabaseAuthRepository` currently fails honestly
with a Bengali "not available yet" message. Mock authentication
exists only for tests/preview and stores no credentials.

## What the real integration needs

1. A Supabase project (created by the project owner).
2. The project URL and **anon (public) key only**, passed at build
   time with `--dart-define`, for example:
   `flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
   - Never commit keys to the repository.
   - Never use the service-role key in the app.
3. Add the `supabase_flutter` package and initialise it in
   `main.dart` from the dart-define values.
4. Implement `SupabaseAuthRepository` with Supabase Auth:
   - `signInWithPassword` for login.
   - `signUp` with the full name in user metadata.
   - `resetPasswordForEmail` with a configured redirect URL.
   - Map Supabase errors to Bengali `AuthFailure` messages
     (wrong password, email already used, weak password, offline).
5. Configure email confirmation and password-reset redirect URLs
   in the Supabase dashboard.
6. Enable Row Level Security on every table before storing mess
   data; policies must restrict rows to mess members.
7. Session persistence and an auth-state listener to route
   signed-in users straight to the dashboard on app start.
8. Tests: keep mock-repository widget tests, add integration
   tests against a Supabase test project if available.

## Security rules that always apply

- No credentials, tokens or service-role keys in Git.
- No plaintext password storage anywhere in the app.
- Passwords are only ever sent to Supabase Auth over HTTPS.
