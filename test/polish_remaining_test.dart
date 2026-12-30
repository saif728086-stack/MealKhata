import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/network_error.dart';
import 'package:mealkhata/core/utils/bangla_date.dart';
import 'package:mealkhata/core/widgets/widgets.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MessRepository extends MockMessRepository {
  @override
  Future<List<Mess>> myMesses() async => const [
    Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager),
  ];
}

class _FailingAccountsRepository extends MockAccountsRepository {
  @override
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    throw const AccountsFailure(networkErrorMessage);
  }

  @override
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month, {
    String? periodId,
  }) async {
    throw const AccountsFailure(networkErrorMessage);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Bangla month names with English digits', () {
    final date = DateTime(2026, 12, 28, 19, 30);
    expect(formatBanglaDate(date), '28 ডিসেম্বর 2026');
    expect(formatBanglaMonth(date), 'ডিসেম্বর 2026');
    expect(formatBanglaDayMonth(date), '28 ডিসেম্বর');
    expect(banglaMonthShortName(date), 'ডিসে');
    expect(formatBanglaDateText('2026-09-05'), '5 সেপ্টেম্বর 2026');
    expect(formatBanglaDateTime(date), '28 ডিসেম্বর 2026, 7:30 অপরাহ্ণ');
  });

  testWidgets('dashboard accounts failure shows errors, not zero figures', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: MessController(_MessRepository()),
          accountsController: AccountsController(_FailingAccountsRepository()),
        ),
      ),
    );
    // Summary and balances each retry with 400ms + 800ms backoff.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(find.text('হিসাব আনা যায়নি'), findsOneWidget);
    expect(find.text('মেস ব্যালেন্স'), findsNothing);
    expect(find.text('0৳'), findsNothing);
    expect(find.text('0.00৳'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('সদস্যদের হিসাব আনা যায়নি'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('সদস্যদের হিসাব আনা যায়নি'), findsOneWidget);

    // Floating pill tab bar: the selected হোম pill is the
    // tap target now (icon + label), still at least 48 tall.
    final homeButton = find.ancestor(
      of: find.byIcon(Icons.home_rounded),
      matching: find.byType(InkWell),
    );
    expect(homeButton, findsOneWidget);
    final size = tester.getSize(homeButton);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(homeButton);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard empty balances are distinct from loading/error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: MessController(_MessRepository()),
          accountsController: AccountsController(MockAccountsRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(
      find.text('সদস্যদের হিসাব নেই'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('সদস্যদের হিসাব নেই'), findsOneWidget);
    expect(find.text('সদস্যদের হিসাব আনা যায়নি'), findsNothing);
  });

  testWidgets('skeleton boxes share one scope animation', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SkeletonScope(
            child: Column(
              children: [
                SkeletonBox(height: 20),
                SkeletonBox(height: 20),
                SkeletonBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SkeletonScope), findsOneWidget);
    expect(find.byType(SkeletonBox), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
