import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/network_error.dart';
import 'package:mealkhata/core/retry.dart';
import 'package:mealkhata/core/widgets/widgets.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/manager_panel_screen.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User reports 2026-12-28 21:05: offline skeleton forever,
/// month close/start, meal request failure, huge deleted
/// snackbar, no meal without bazar.
void main() {
  test('withRetry times out a hanging attempt instead of forever', () async {
    var calls = 0;
    await expectLater(
      withRetry(
        () {
          calls++;
          return Completer<int>().future; // never completes
        },
        maxAttempts: 2,
        baseDelay: const Duration(milliseconds: 10),
        attemptTimeout: const Duration(milliseconds: 50),
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(calls, 2);
  });

  testWidgets('offline with cache still shows retry + last details options', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'offline_cache_my_messes':
          '[{"id":"m1","name":"mess mela","my_role":"manager",'
          '"my_status":"active","my_can_add":false}]',
    });
    final controller = MessController(
      MockMessRepository(failure: const MessFailure(networkErrorMessage)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: controller,
          accountsController: AccountsController(MockAccountsRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    // Two options visible even though a cache exists.
    expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    expect(find.text('সর্বশেষ ডিটেইলস'), findsOneWidget);
    expect(controller.myMesses, isEmpty);
    // Tapping last details loads the cached mess.
    await tester.tap(find.text('সর্বশেষ ডিটেইলস'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(controller.myMesses.single.name, 'mess mela');
    expect(controller.isOfflineCached, isTrue);
    // Loading the cached mess triggers one more refresh attempt;
    // let its retry timers run out.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
    }
  });

  test('meal add blocked before any bazar, allowed after', () async {
    final repo = MockAccountsRepository();
    final controller = AccountsController(repo);
    // No bazar yet (summary totalBazar 0).
    final blocked = await controller.addMeals('m1', const [
      MealInput(userId: 'u1', lunch: 1),
    ]);
    expect(blocked, isFalse);
    expect(controller.errorMessage, AccountsController.bazarFirstMessage);
    expect(repo.addCalls, 0);
    // Bazar exists now.
    repo.value = const DashboardSummary(totalBazar: 400);
    final ok = await controller.addMeals('m1', const [
      MealInput(userId: 'u1', lunch: 1),
    ]);
    expect(ok, isTrue);
    expect(repo.addCalls, 1);
  });

  testWidgets('compact snackbar is one row and auto-dismisses', (tester) async {
    var undone = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showCompactSnackBar(
                  context,
                  message: 'হিসাব মুছে ফেলা হয়েছে',
                  actionLabel: 'ফিরিয়ে আনুন',
                  duration: const Duration(seconds: 5),
                  onAction: () => undone = true,
                ),
                child: const Text('মুছুন'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('মুছুন'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('হিসাব মুছে ফেলা হয়েছে'), findsOneWidget);
    expect(find.text('ফিরিয়ে আনুন'), findsOneWidget);
    final snackSize = tester.getSize(find.byType(SnackBar));
    expect(snackSize.height, lessThan(80));
    // Auto-dismiss after duration.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('হিসাব মুছে ফেলা হয়েছে'), findsNothing);
    expect(undone, isFalse);
  });

  testWidgets('manager panel has month close and new month options', (
    tester,
  ) async {
    final repo = MockMessRepository();
    repo.memberList.add(
      const MessMember(id: 'u1', name: 'rafi', role: MessRole.manager),
    );
    final messController = MessController(repo);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ManagerPanelScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(
            MockAccountsRepository()
              ..periodsValue = [
                AccountingPeriod(
                  id: 'p1',
                  startDate: DateTime(2026, 12, 1),
                  status: 'open',
                ),
              ],
          ),
          messController: messController,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('মাস বন্ধ করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('মাস বন্ধ করুন'), findsOneWidget);
    expect(find.text('নতুন মাস শুরু করুন'), findsOneWidget);
    // Open month blocks new month, with the reason on the item.
    expect(
      find.text('চলমান মাস বন্ধ না করলে নতুন মাস শুরু হবে না'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('নতুন মাস শুরু করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন মাস শুরু করুন'));
    await tester.pumpAndSettle();
    expect(find.textContaining('চলমান মাস এখনো বন্ধ হয়নি'), findsOneWidget);
    expect(repo.startPeriodCalls, 0);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    // Close flow asks confirmation first.
    await tester.ensureVisible(find.text('মাস বন্ধ করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('মাস বন্ধ করুন'));
    await tester.pumpAndSettle();
    expect(find.text('মাস বন্ধ করবেন?'), findsOneWidget);
    expect(repo.closePeriodCalls, 0);
  });

  test('close/start period controller calls repository', () async {
    final repo = MockMessRepository();
    final controller = MessController(repo);
    expect(await controller.closeCurrentPeriod('m1'), isTrue);
    expect(await controller.startNewPeriod('m1'), isTrue);
    expect(repo.closePeriodCalls, 1);
    expect(repo.startPeriodCalls, 1);
  });
}
