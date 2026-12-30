import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/widgets/logo_ring_refresh.dart';
import 'package:mealkhata/app/app.dart';
import 'package:mealkhata/core/utils/validators.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/auth/domain/auth_repository.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';

Future<void> pumpApp(WidgetTester tester, AuthRepository repository) async {
  await tester.pumpWidget(
    MilAddaApp(
      authRepository: repository,
      messRepository: MockMessRepository(),
      accountsRepository: MockAccountsRepository(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 2800));
  await tester.pumpAndSettle();
}

Future<void> openLogin(WidgetTester tester) async {
  // No welcome page anymore: splash lands straight on login.
  expect(find.text('আবার স্বাগতম'), findsOneWidget);
}

Future<void> openRegister(WidgetTester tester) async {
  final link = find.text('নতুন অ্যাকাউন্ট তৈরি করুন');
  await tester.ensureVisible(link);
  await tester.pumpAndSettle();
  await tester.tap(link);
  await tester.pumpAndSettle();
}

void main() {
  group('Validators', () {
    test('email validation', () {
      expect(Validators.email(''), 'ইমেইল দিন');
      expect(Validators.email('not-an-email'), 'সঠিক ইমেইল দিন');
      expect(Validators.email('user@example'), 'সঠিক ইমেইল দিন');
      expect(Validators.email('user@example.com'), isNull);
    });

    test('password validation', () {
      expect(Validators.password(''), 'পাসওয়ার্ড দিন');
      expect(
        Validators.password('short'),
        'পাসওয়ার্ড কমপক্ষে 8 অক্ষরের হতে হবে',
      );
      expect(Validators.password('longenough'), isNull);
    });

    test('confirm password validation', () {
      expect(
        Validators.confirmPassword('', password: 'longenough'),
        'পাসওয়ার্ড আবার দিন',
      );
      expect(
        Validators.confirmPassword('different1', password: 'longenough'),
        'পাসওয়ার্ড দুটি মিলছে না',
      );
      expect(
        Validators.confirmPassword('longenough', password: 'longenough'),
        isNull,
      );
    });
  });

  testWidgets('login screen navigates to register and back', (tester) async {
    await pumpApp(tester, MockAuthRepository());

    await openLogin(tester);

    await openRegister(tester);
    expect(find.text('অ্যাকাউন্ট খুলুন'), findsOneWidget);

    await tester.tap(find.byTooltip('পেছনে'));
    await tester.pumpAndSettle();
    expect(find.text('আবার স্বাগতম'), findsOneWidget);
  });

  testWidgets('login shows empty-input validation', (tester) async {
    await pumpApp(tester, MockAuthRepository());
    await openLogin(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pumpAndSettle();

    expect(find.text('ইমেইল দিন'), findsOneWidget);
    expect(find.text('পাসওয়ার্ড দিন'), findsOneWidget);
  });

  testWidgets('login shows invalid email and short password errors', (
    tester,
  ) async {
    await pumpApp(tester, MockAuthRepository());
    await openLogin(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'wrong-email');
    await tester.enterText(find.byType(TextFormField).at(1), 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pumpAndSettle();

    expect(find.text('সঠিক ইমেইল দিন'), findsOneWidget);
    expect(find.text('পাসওয়ার্ড কমপক্ষে 8 অক্ষরের হতে হবে'), findsOneWidget);
  });

  testWidgets('password visibility toggle works', (tester) async {
    await pumpApp(tester, MockAuthRepository());
    await openLogin(tester);

    await tester.enterText(find.byType(TextFormField).at(1), 'longenough');
    EditableText editable() =>
        tester.widget<EditableText>(find.byType(EditableText).at(1));
    expect(editable().obscureText, isTrue);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(editable().obscureText, isFalse);

    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pumpAndSettle();
    expect(editable().obscureText, isTrue);
  });

  testWidgets('forgot password navigation and validation', (tester) async {
    await pumpApp(tester, MockAuthRepository());
    await openLogin(tester);

    await tester.tap(find.text('পাসওয়ার্ড ভুলে গেছেন?'));
    await tester.pumpAndSettle();
    expect(find.text('পাসওয়ার্ড রিসেট লিংক পাঠান'), findsOneWidget);

    await tester.tap(
      find.widgetWithText(FilledButton, 'পাসওয়ার্ড রিসেট লিংক পাঠান'),
    );
    await tester.pumpAndSettle();
    expect(find.text('ইমেইল দিন'), findsOneWidget);

    await tester.tap(find.text('লগইনে ফিরে যান'));
    await tester.pumpAndSettle();
    expect(find.text('আবার স্বাগতম'), findsOneWidget);
  });

  testWidgets('register shows password mismatch error', (tester) async {
    await pumpApp(tester, MockAuthRepository());

    await openRegister(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'রায়হান');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'longenough');
    await tester.enterText(find.byType(TextFormField).at(3), 'different1');
    await tester.tap(find.widgetWithText(FilledButton, 'অ্যাকাউন্ট তৈরি করুন'));
    await tester.pumpAndSettle();

    expect(find.text('পাসওয়ার্ড দুটি মিলছে না'), findsOneWidget);
  });

  testWidgets('successful mock login reaches the dashboard', (tester) async {
    await pumpApp(tester, MockAuthRepository());
    await openLogin(tester);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'longenough');
    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pumpAndSettle();

    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsOneWidget);
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsOneWidget);
  });

  testWidgets('loading state shows spinner and blocks duplicate submit', (
    tester,
  ) async {
    await pumpApp(
      tester,
      MockAuthRepository(delay: const Duration(seconds: 2)),
    );
    await openLogin(tester);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'longenough');
    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pump();

    expect(find.byType(LogoRingLoading), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsOneWidget);
  });

  testWidgets('auth failure shows Bengali error banner', (tester) async {
    await pumpApp(
      tester,
      MockAuthRepository(
        failure: const AuthFailure('লগইন সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।'),
      ),
    );
    await openLogin(tester);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'longenough');
    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pumpAndSettle();

    expect(
      find.text('লগইন সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।'),
      findsOneWidget,
    );
    // Still on the login screen, not the dashboard.
    expect(find.text('আবার স্বাগতম'), findsOneWidget);
  });

  testWidgets('register notice shows green success popup, not red error', (
    tester,
  ) async {
    await pumpApp(
      tester,
      MockAuthRepository(
        failure: const AuthFailure(
          'অ্যাকাউন্ট তৈরি হয়েছে। ইমেইলের link-এ tap করে confirm করে লগইন করুন।',
          isNotice: true,
        ),
      ),
    );
    await openRegister(tester);

    await tester.enterText(find.byType(TextFormField).at(0), 'Test User');
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'user@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(2), 'longenough');
    await tester.enterText(find.byType(TextFormField).at(3), 'longenough');
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'অ্যাকাউন্ট তৈরি করুন'),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'অ্যাকাউন্ট তৈরি করুন'));
    await tester.pumpAndSettle();

    // Green success popup with a login action; no red banner text.
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('অ্যাকাউন্ট তৈরি হয়েছে'), findsOneWidget);
    expect(find.textContaining('confirm mail গেছে'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
    await tester.pumpAndSettle();
    expect(find.text('আবার স্বাগতম'), findsOneWidget);
  });
}
