# মিল আড্ডা (Mil Adda)

মেসের সদস্য, প্রতিদিনের মিল, বাজার খরচ, জমা টাকা আর মাসের হিসাব
সহজে রাখার বাংলা অ্যাপ।

A simple Bengali mess management Android app for managing members,
daily meals, bazar expenses, deposits and monthly accounts.

## অবস্থা (Status)

Premium UI foundation, authentication foundation ও mess তৈরি/যোগ দেওয়ার
foundation তৈরি: Orange & Cream design system, Hind Siliguri বাংলা font,
reusable component, welcome / login / registration / forgot-password,
আমার মেস / মেস তৈরি / মেসে যোগ দিন স্ক্রিন বাংলা validation সহ।
Supabase connect করা হয়েছে: আসল লগইন, মেস তৈরি (কোডসহ) আর কোড দিয়ে
যোগ দেওয়া server-side RLS দিয়ে সুরক্ষিত। Migration run ও phone-এ
end-to-end যাচাই বাকি (দেখুন docs/supabase-auth.md)।

## প্রযুক্তি (Tech stack)

- Flutter (stable) + Dart
- Android first
- Supabase (পরে যোগ হবে)
- GitHub Actions দিয়ে analyze, test ও debug APK build

## প্রজেক্ট কাঠামো (Project structure)

```text
lib/
  main.dart
  app/
    app.dart
    theme/        app_colors.dart, app_theme.dart
    routes/       app_routes.dart
  core/
    constants/    app_constants.dart, app_spacing.dart
    utils/
    widgets/      reusable UI components (widgets.dart)
assets/
  fonts/          Hind Siliguri (OFL license)
  features/
    dashboard/
      presentation/dashboard_screen.dart
test/
  widget_test.dart, components_test.dart
```

## রঙ (Design system)

| কাজ | রঙ |
| --- | --- |
| Primary orange | `#F97316` |
| Dark orange | `#EA580C` |
| Light orange | `#FDBA74` |
| Background cream | `#FFF8F2` |
| Card | `#FFFFFF` |
| Primary text | `#292524` |
| Secondary text | `#78716C` |
| Success | `#16A34A` |
| Error | `#DC2626` |

## চালানো (Run locally)

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Debug APK বানাতে:

```bash
flutter build apk --debug
```

GitHub-এ push করলেই **Android Build** workflow চলবে এবং তৈরি
debug APK artifact হিসেবে পাওয়া যাবে।
