import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

/// History follows the viewed period/month like the dashboard
/// and বিস্তারিত হিসাব: a picked (closed) period shows only its
/// own entries, a calendar month only that month's — never the
/// latest entries across all periods.
void main() {
  String iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  AccountEntry entry(String id, String member, DateTime date) => AccountEntry(
    id: id,
    table: 'bazar_entries',
    title: 'বাজার',
    amount: 500,
    date: iso(date),
    memberName: member,
  );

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

  /// Closed-period entry (day 5) plus open-period entry (day 20)
  /// in the same calendar month, and one entry last month. The
  /// closed entry lives only in the period map: the calendar
  /// current month resolves to the open period, so it must not
  /// leak into the চলমান history either.
  MockAccountsRepository repository() {
    final now = DateTime.now();
    return MockAccountsRepository()
      ..historyValue = [
        entry('open-entry', 'open-member', DateTime(now.year, now.month, 20)),
        entry(
          'prev-entry',
          'prev-member',
          DateTime(now.year, now.month - 1, 15),
        ),
      ]
      ..historyByPeriodId = {
        'closed-1': [
          entry(
            'closed-entry',
            'closed-member',
            DateTime(now.year, now.month, 5),
          ),
        ],
      };
  }

  test('closed period history returns only its own entries', () async {
    final repo = repository();
    final controller = AccountsController(repo);
    final now = DateTime.now();

    controller.selectPeriod(closedPeriod());
    final entries = await controller.history('m1');

    expect([for (final e in entries) e.id], ['closed-entry']);
    expect(repo.lastHistoryMessId, 'm1');
    expect(repo.lastHistoryPeriodId, 'closed-1');
    expect(repo.lastHistoryMonth, DateTime(now.year, now.month));
  });

  test('history filters by the selected calendar month', () async {
    final repo = repository();
    final controller = AccountsController(repo);
    final now = DateTime.now();

    // Current month, no period picked: open period's entries,
    // not the closed period's and not last month's.
    var entries = await controller.history('m1');
    expect([for (final e in entries) e.id], ['open-entry']);
    expect(repo.lastHistoryPeriodId, isNull);
    expect(repo.lastHistoryMonth, DateTime(now.year, now.month));

    // Stepping back a month queries that month only.
    expect(controller.changeMonth(-1), isTrue);
    entries = await controller.history('m1');
    expect([for (final e in entries) e.id], ['prev-entry']);
    expect(repo.lastHistoryPeriodId, isNull);
    expect(repo.lastHistoryMonth, DateTime(now.year, now.month - 1));
  });

  testWidgets('history screen shows view label and arrows step months', (
    tester,
  ) async {
    final repo = repository();
    final controller = AccountsController(repo)..selectPeriod(closedPeriod());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.member,
          ),
          accountsController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Closed period: label in the title, only its entry.
    expect(find.textContaining('বন্ধ মাস'), findsOneWidget);
    expect(find.text('বাজার — closed-member'), findsOneWidget);
    expect(find.text('বাজার — open-member'), findsNothing);
    expect(repo.lastHistoryPeriodId, 'closed-1');

    // Forward arrow clears the period back to চলমান, like the
    // detailed screen.
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(controller.selectedPeriod, isNull);
    expect(controller.isCurrentMonth, isTrue);
    expect(find.text(controller.viewFullLabel), findsOneWidget);
    expect(find.text('বাজার — open-member'), findsOneWidget);
    expect(find.text('বাজার — closed-member'), findsNothing);
    expect(repo.lastHistoryPeriodId, isNull);

    // Back arrow steps to the previous calendar month only.
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('বাজার — prev-member'), findsOneWidget);
    expect(find.text('বাজার — open-member'), findsNothing);
  });

  testWidgets('history tabs filter by type: সব মিল জমা বাজার খরচ', (
    tester,
  ) async {
    final now = DateTime.now();
    AccountEntry typed(
      String id,
      String table,
      String title,
      double amount,
      String member,
    ) => AccountEntry(
      id: id,
      table: table,
      title: title,
      amount: amount,
      date: iso(DateTime(now.year, now.month, 2)),
      memberName: member,
    );
    final repo = MockAccountsRepository()
      ..historyValue = [
        typed('e1', 'meal_entries', 'মিল', 2.5, 'rafi'),
        typed('e2', 'deposits', 'জমা', 1000, 'nabil'),
        typed('e3', 'bazar_entries', 'বাজার খরচ', 500, 'sakib'),
        typed('e4', 'expenses', 'অন্যান্য খরচ', 200, 'tanvir'),
      ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(id: 'm1', name: 'mess mela'),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // সব: every type, each with its unit.
    for (final title in [
      'মিল — rafi',
      'জমা — nabil',
      'বাজার খরচ — sakib',
      'অন্যান্য খরচ — tanvir',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    expect(find.text('2.5 মিল'), findsOneWidget);
    expect(find.text('1000 ৳'), findsOneWidget);

    // জমা tab (first match is the tab, then the entry chip).
    await tester.tap(find.text('জমা').first);
    await tester.pumpAndSettle();
    expect(find.text('জমা হিসাব'), findsOneWidget);
    expect(find.text('1টি  •  মোট 1000 ৳'), findsOneWidget);
    expect(find.text('জমা — nabil'), findsOneWidget);
    expect(find.text('মিল — rafi'), findsNothing);
    expect(find.text('বাজার খরচ — sakib'), findsNothing);

    // বাজার and খরচ are separate kinds, never mixed.
    await tester.tap(find.text('বাজার').first);
    await tester.pumpAndSettle();
    expect(find.text('বাজার খরচ — sakib'), findsOneWidget);
    expect(find.text('অন্যান্য খরচ — tanvir'), findsNothing);

    await tester.tap(find.text('খরচ').first);
    await tester.pumpAndSettle();
    expect(find.text('অন্যান্য খরচ — tanvir'), findsOneWidget);
    expect(find.text('বাজার খরচ — sakib'), findsNothing);

    await tester.tap(find.text('মিল').first);
    await tester.pumpAndSettle();
    expect(find.text('মিল — rafi'), findsOneWidget);
    expect(find.text('1টি  •  মোট 2.5 মিল'), findsOneWidget);

    await tester.tap(find.text('সব').first);
    await tester.pumpAndSettle();
    expect(find.text('সব হিসাব'), findsOneWidget);
    expect(find.text('4টি'), findsOneWidget);
    expect(find.text('জমা — nabil'), findsOneWidget);
  });

  testWidgets('monthly report shows summary header and পাওনা/বাকি cards', (
    tester,
  ) async {
    // Tall surface so all three member cards are on screen.
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockAccountsRepository()
      ..balancesValue = const [
        MemberBalance(
          userId: 'u1',
          name: 'Rafi',
          role: 'manager',
          meals: 10,
          deposits: 2000,
          cost: 1500,
          balance: 500,
        ),
        MemberBalance(
          userId: 'u2',
          name: 'Nabil',
          role: 'member',
          meals: 8,
          deposits: 1000,
          cost: 1300,
          balance: -300,
        ),
        MemberBalance(
          userId: 'u3',
          name: 'Sakib',
          role: 'member',
          meals: 0,
          deposits: 0,
          cost: 0,
          balance: 0,
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ReportScreen(
          mess: const Mess(id: 'm1', name: 'mess mela'),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Summary header totalled from the rows.
    expect(find.text('সারসংক্ষেপ'), findsOneWidget);
    expect(find.text('3 জন সদস্য'), findsOneWidget);
    expect(find.text('মোট মিল'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('মোট জমা'), findsOneWidget);
    expect(find.text('3000 ৳'), findsOneWidget);
    expect(find.text('মোট খরচ'), findsOneWidget);
    expect(find.text('2800 ৳'), findsOneWidget);
    expect(find.text('মোট পাওনা 500 ৳'), findsOneWidget);
    expect(find.text('মোট বাকি 300 ৳'), findsOneWidget);

    // Avatar initials, role, and clear পাওনা/বাকি/settled pills.
    expect(find.text('R'), findsOneWidget);
    expect(find.text('N'), findsOneWidget);
    expect(find.text('ম্যানেজার'), findsOneWidget);
    expect(find.text('পাওনা 500 ৳'), findsOneWidget);
    expect(find.text('বাকি 300 ৳'), findsOneWidget);
    expect(find.text('হিসাব মিলেছে'), findsOneWidget);
  });

  testWidgets('history and report fit 360px with data', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final repo = MockAccountsRepository()
      ..historyValue = [
        AccountEntry(
          id: 'e1',
          table: 'bazar_entries',
          title: 'বাজার খরচ',
          amount: 12500,
          date: iso(DateTime(now.year, now.month, 2)),
          memberName: 'a-very-long-member-name-here',
        ),
      ]
      ..balancesValue = const [
        MemberBalance(
          userId: 'u1',
          name: 'a-very-long-member-name-here',
          role: 'manager',
          meals: 62.5,
          deposits: 12500,
          cost: 11800.75,
          balance: 699.25,
        ),
      ];
    final controller = AccountsController(repo);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(id: 'm1', name: 'mess mela'),
          accountsController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('12500 ৳'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ReportScreen(
          mess: const Mess(id: 'm1', name: 'mess mela'),
          accountsController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('সারসংক্ষেপ'), findsOneWidget);
    expect(find.text('পাওনা 699.25 ৳'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
