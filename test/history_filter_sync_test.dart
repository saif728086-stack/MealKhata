import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

/// ইতিহাস filter sync (Rayhan, 2026-12-31): the মিল chip was
/// selected (orange) while the page below still showed
/// সব হিসাব with the mixed list. Chip, header count/title and
/// the visible page must always agree — after a chip tap,
/// after a swipe, after vertical scrolling, and after the
/// silent live refresh reloads the entries.
void main() {
  String iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  AccountEntry entry(String id, String table, String title, String member) {
    final now = DateTime.now();
    return AccountEntry(
      id: id,
      table: table,
      title: title,
      amount: table == 'meal_entries' ? 2.5 : 3000,
      date: iso(DateTime(now.year, now.month, 15)),
      memberName: member,
    );
  }

  List<AccountEntry> entries({int extraMeals = 0}) => [
    for (var i = 0; i < 3 + extraMeals; i++)
      entry('meal-$i', 'meal_entries', 'মিল', 'meal-member-$i'),
    for (var i = 0; i < 2; i++)
      entry('dep-$i', 'deposits', 'জমা', 'dep-member-$i'),
  ];

  Future<MockAccountsRepository> pumpHistory(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockAccountsRepository()..historyValue = entries();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.member,
          ),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('chip tap shows that category page and header', (tester) async {
    await pumpHistory(tester);
    expect(find.text('সব হিসাব'), findsOneWidget);
    expect(find.text('5টি'), findsOneWidget);

    await tester.tap(find.text('মিল').first);
    await tester.pumpAndSettle();

    expect(find.text('মিল হিসাব'), findsOneWidget);
    expect(find.textContaining('3টি'), findsOneWidget);
    expect(find.text('সব হিসাব'), findsNothing);
    expect(find.text('জমা — dep-member-0'), findsNothing);
    expect(find.text('মিল — meal-member-0'), findsOneWidget);
  });

  testWidgets('month step reload keeps chip and page in sync', (tester) async {
    await pumpHistory(tester);
    await tester.tap(find.text('জমা').first);
    await tester.pumpAndSettle();
    expect(find.text('জমা হিসাব'), findsOneWidget);

    // Stepping months reloads through the skeleton; coming
    // back must land on the same জমা page, not সব.
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(find.text('জমা হিসাব'), findsOneWidget);
    expect(find.text('সব হিসাব'), findsNothing);
    expect(find.text('মিল — meal-member-0'), findsNothing);
    expect(find.text('জমা — dep-member-0'), findsOneWidget);
  });

  testWidgets('swipe moves chip with the page; vertical scroll does not', (
    tester,
  ) async {
    await pumpHistory(tester);

    // Vertical scroll inside the list must not change page.
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('সব হিসাব'), findsOneWidget);

    // Horizontal swipe to the মিল page: chip/header follow.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('মিল হিসাব'), findsOneWidget);
    expect(find.text('জমা — dep-member-0'), findsNothing);

    // Swipe back: সব again.
    await tester.fling(find.byType(PageView), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('সব হিসাব'), findsOneWidget);
    expect(find.text('5টি'), findsOneWidget);
  });
}
