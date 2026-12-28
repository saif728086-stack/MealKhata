import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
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

/// A period closed mid-month and the open one that replaced it
/// share the current calendar month: the calendar view only
/// reaches the open one, so the closed one must be pickable.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  AccountingPeriod closedPeriod() {
    final now = DateTime.now();
    return AccountingPeriod(
      id: 'closed-1',
      messId: 'm1',
      startDate: DateTime(now.year, now.month, 1),
      endDate: DateTime(now.year, now.month, 10),
      status: 'closed',
    );
  }

  AccountingPeriod openPeriod() {
    final now = DateTime.now();
    return AccountingPeriod(
      id: 'open-1',
      messId: 'm1',
      startDate: DateTime(now.year, now.month, 10),
      status: 'open',
    );
  }

  test('AccountingPeriod parses accounting_periods rows', () {
    final closed = AccountingPeriod.fromJson({
      'id': 'p1',
      'mess_id': 'm1',
      'start_date': '2026-12-01',
      'end_date': '2026-12-28',
      'status': 'closed',
    });
    expect(closed.isClosed, isTrue);
    expect(closed.startDate, DateTime(2026, 12, 1));
    expect(closed.endDate, DateTime(2026, 12, 28));

    final open = AccountingPeriod.fromJson({
      'id': 'p2',
      'mess_id': 'm1',
      'start_date': '2026-12-28',
      'end_date': null,
      'status': 'open',
    });
    expect(open.isOpen, isTrue);
    expect(open.endDate, isNull);
    expect(
      AccountsController.periodLabel(closed),
      'বন্ধ মাস: 1 ডিসেম্বর 2026 – 28 ডিসেম্বর 2026',
    );
    expect(
      AccountsController.periodLabel(open),
      'চলমান মাস: 28 ডিসেম্বর 2026 – এখন পর্যন্ত',
    );
  });

  test('selecting a closed period queries by periodId everywhere', () async {
    final repo = MockAccountsRepository()
      ..periodsValue = [openPeriod(), closedPeriod()];
    final controller = AccountsController(repo);

    expect(await controller.periods('m1'), hasLength(2));
    expect(repo.lastPeriodsMessId, 'm1');

    controller.selectPeriod(closedPeriod());
    expect(controller.selectedPeriod?.id, 'closed-1');
    // Same calendar month as the open period, still not current.
    expect(controller.isCurrentMonth, isFalse);
    expect(controller.viewLabel, contains('বন্ধ মাস'));
    expect(controller.viewFullLabel, contains('বন্ধ মাস:'));

    await controller.loadSummary('m1');
    await controller.memberBalances('m1');
    await controller.detailedMonth('m1');
    expect(repo.lastSummaryPeriodId, 'closed-1');
    expect(repo.lastBalancesPeriodId, 'closed-1');
    // Detailed view takes the period-filter path, not dates.
    expect(repo.lastDetailedPeriodId, 'closed-1');
  });

  test('period cache keys are distinct from calendar month keys', () async {
    final repo = MockAccountsRepository();
    final controller = AccountsController(repo);
    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    await controller.loadSummary('m1');
    await controller.memberBalances('m1');
    await controller.detailedMonth('m1');

    controller.selectPeriod(closedPeriod());
    await controller.loadSummary('m1');
    await controller.memberBalances('m1');
    await controller.detailedMonth('m1');

    // OfflineCache.save is fire-and-forget; let it land.
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    expect(keys, contains('offline_cache_summary_m1_$monthKey'));
    expect(keys, contains('offline_cache_summary_m1_period_closed-1'));
    expect(keys, contains('offline_cache_balances_m1_$monthKey'));
    expect(keys, contains('offline_cache_balances_m1_period_closed-1'));
    expect(keys, contains('offline_cache_detailed_m1_$monthKey'));
    expect(keys, contains('offline_cache_detailed_m1_period_closed-1'));
  });

  test('selectMonth and changeMonth arrows clear the period', () async {
    final repo = MockAccountsRepository();
    final controller = AccountsController(repo);
    final now = DateTime.now();

    controller.selectPeriod(closedPeriod());
    expect(controller.selectMonth(DateTime(now.year, now.month - 1)), isTrue);
    expect(controller.selectedPeriod, isNull);
    expect(controller.selectedMonth, DateTime(now.year, now.month - 1));

    await controller.loadSummary('m1');
    expect(repo.lastSummaryPeriodId, isNull);

    // Back arrow from a closed period: previous calendar month.
    controller.selectPeriod(closedPeriod());
    expect(controller.changeMonth(-1), isTrue);
    expect(controller.selectedPeriod, isNull);
    expect(controller.selectedMonth, DateTime(now.year, now.month - 1));

    // Forward arrow from a closed period in the current month:
    // back to the চলমান month, not blocked as future.
    controller.selectPeriod(closedPeriod());
    expect(controller.changeMonth(1), isTrue);
    expect(controller.selectedPeriod, isNull);
    expect(controller.isCurrentMonth, isTrue);
  });

  testWidgets('dashboard pill opens picker and closed period loads', (
    tester,
  ) async {
    final repo = MockAccountsRepository()
      ..periodsValue = [openPeriod(), closedPeriod()];
    final accounts = AccountsController(repo);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: MessController(_MessRepository()),
          accountsController: accounts,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Clear dropdown affordance on the month pill.
    expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_drop_down));
    await tester.pumpAndSettle();

    expect(find.text('মাস বেছে নিন'), findsOneWidget);
    expect(find.text('চলমান মাস'), findsOneWidget);
    expect(
      find.text(AccountsController.periodLabel(closedPeriod())),
      findsOneWidget,
    );
    expect(
      find.text(AccountsController.periodLabel(openPeriod())),
      findsOneWidget,
    );

    await tester.tap(find.text(AccountsController.periodLabel(closedPeriod())));
    await tester.pumpAndSettle();

    expect(accounts.selectedPeriod?.id, 'closed-1');
    expect(accounts.isCurrentMonth, isFalse);
    expect(repo.lastSummaryPeriodId, 'closed-1');
    expect(repo.lastBalancesPeriodId, 'closed-1');
    // Pill + badge now say বন্ধ মাস instead of চলমান.
    expect(find.textContaining('বন্ধ মাস'), findsWidgets);
  });
}
