import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/network_error.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/my_mess_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No internet + no cache must show the network error state,
/// never the "no mess yet" empty state (user screenshot bug).
void main() {
  MessController failingController() => MessController(
    MockMessRepository(failure: const MessFailure(networkErrorMessage)),
  );

  Future<void> pump(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: screen));
    // withRetry waits 400ms + 800ms before giving up.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  testWidgets('dashboard offline shows network error, not empty state', (
    tester,
  ) async {
    await pump(
      tester,
      DashboardScreen(
        authController: AuthController(MockAuthRepository()),
        messController: failingController(),
        accountsController: AccountsController(MockAccountsRepository()),
      ),
    );
    expect(find.text('ইন্টারনেট সংযোগ নেই'), findsOneWidget);
    expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    expect(find.text('সর্বশেষ ডিটেইলস'), findsOneWidget);
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsNothing);
    // No cache in test: tapping shows the no-saved-info message.
    await tester.tap(find.text('সর্বশেষ ডিটেইলস'));
    await tester.pumpAndSettle();
    expect(find.text('আগের কোনো তথ্য সংরক্ষিত নেই'), findsOneWidget);
  });

  testWidgets('my mess offline shows network error, not empty state', (
    tester,
  ) async {
    await pump(tester, MyMessScreen(controller: failingController()));
    expect(find.text('ইন্টারনেট সংযোগ নেই'), findsOneWidget);
    expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    expect(find.text('সর্বশেষ ডিটেইলস'), findsOneWidget);
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsNothing);
    expect(find.text('মেস তৈরি করুন / মেসে যোগ দিন'), findsNothing);
  });

  test('showLastCachedDetails returns cached mess when cache exists', () async {
    SharedPreferences.setMockInitialValues({
      'offline_cache_my_messes':
          '[{"id":"m1","name":"mess mela","my_role":"manager",'
          '"my_status":"active","my_can_add":false}]',
    });
    final controller = failingController();
    expect(await controller.showLastCachedDetails(), isTrue);
    expect(controller.myMesses.single.name, 'mess mela');
    expect(controller.isOfflineCached, isTrue);
    expect(controller.errorMessage, isNull);
  });

  test('showLastCachedDetails returns false with no cache', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = failingController();
    expect(await controller.showLastCachedDetails(), isFalse);
  });
}
