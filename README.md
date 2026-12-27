# মিল আড্ডা (Mil Adda)

মেসের সদস্য, প্রতিদিনের মিল, বাজার খরচ, জমা টাকা আর মাসের হিসাব
সহজে রাখার বাংলা অ্যাপ।

A Bengali-first mess management Android app: members, daily meals,
bazar expenses, deposits and monthly accounts with real Supabase
authentication and row-level security.

## Features

- Email/password registration, login, password reset, persistent
  session, Bengali error messages, green registration-success popup.
- Create a mess (creator becomes ম্যানেজার) or join with an invite
  code / `miladda://join/CODE` link. One user belongs to one mess.
  Roles are ম্যানেজার (manager) and সদস্য (member) only.
- Meal, bazar, deposit and shared-expense entry (manager writes,
  members read; enforced by RLS, not just UI).
- Dashboard with real monthly figures, manager panel, profile page.
- History with manager delete, monthly per-member report with
  copy-as-text export, member remove / role change, month
  close/reopen (closed months reject entry writes server-side).

## Accounting rules

- Meal rate = total bazar ÷ total meals (0 when there are no meals;
  no division by zero).
- Member meal cost = member meals × meal rate.
- Shared expenses are split equally among active members.
- Member balance = deposits − meal cost − shared expense share.
  Positive = পাওনা, negative = বাকি.
- Money is PostgreSQL `numeric(12,2)`; meal quantity `numeric(6,2)`.
  Calculations run server-side in `dashboard_summary` /
  `member_balances` RPCs and are unit-tested against the blueprint
  fixture (5 members, bazar ৳18,000, 300 meals, rate ৳60).

## Tech stack

Flutter (Material 3), Dart, Supabase (PostgreSQL, Auth, RLS),
GitHub Actions for format/analyze/test/debug APK.
Android application ID `com.mealkhata.app`.
Design: orange `#F97316`, cream `#FFF8F2`, Hind Siliguri font,
three ascending bars logo.

## Supabase setup

1. Create a Supabase project; enable Email auth.
2. Add redirect URL `miladda://auth-callback`
   (Authentication → URL Configuration).
3. Run migrations in `supabase/migrations/` in order via SQL Editor.
4. Put the project URL and publishable key in
   `lib/core/config/supabase_config.dart` (or `--dart-define`).
   Never commit the service-role key or database password.

## Build

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --debug
```

CI (`.github/workflows/android-build.yml`) runs the same checks and
uploads the `miladda-debug-apk` artifact on every push to `main`.
Release signing is not configured yet; the debug APK is for direct
testing, not Play Store release.

## Known limitations

- Custom SMTP email not configured yet (Supabase default email only
  reaches project team addresses, rate-limited).
- No PDF export, push notifications, chat, duty schedule or offline
  sync yet; nothing in the UI pretends otherwise.
- Header name can fall back to 'সদস্য' after an app restart with a
  restored session.
