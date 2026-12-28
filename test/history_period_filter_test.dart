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
}
