import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/accounts/presentation/detailed_account_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('empty meal cell shows pencil and opens meal add', (
    tester,
  ) async {
    final now = DateTime.now();
    final accounts = MockAccountsRepository()
      ..detailedValue = DetailedMonth(
        meals: [
          MealDayEntry(
            id: 'm1',
            userId: 'u1',
            name: 'Saif',
            date: now,
            breakfast: 0.5,
            lunch: 1,
            dinner: 1,
            quantity: 2.5,
          ),
        ],
      );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DetailedAccountScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(accounts),
          messController: MessController(
            MockMessRepository()
              ..memberList.clear()
              ..memberList.addAll(const [
                MessMember(id: 'u1', name: 'Saif', role: MessRole.manager),
                MessMember(id: 'u2', name: 'Rafi', role: MessRole.member),
              ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Rafi has no meal that date: empty cell.
    expect(find.text('—'), findsOneWidget);
    // Pencils: সর্বমোট cell, Saif's filled cell, Rafi's empty cell.
    final pencils = find.byIcon(Icons.edit_outlined);
    expect(pencils, findsNWidgets(3));

    await tester.tap(pencils.at(2));
    await tester.pumpAndSettle();
    // Meal add opens scoped to the empty cell's member.
    expect(find.text('মিল যুক্ত'), findsWidgets);
    expect(find.textContaining('-এর মিল যুক্ত'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate meal shows clear message, not generic', (
    tester,
  ) async {
    const mess = Mess(
      id: 'm1',
      name: 'mess mela',
      code: 'SP5LRG',
      myRole: MessRole.manager,
    );
    // Member already has today's meal, but the screen loads
    // with an empty already-list (stale), so the member can be
    // set; submit must re-check and say it plainly.
    final accounts = MockAccountsRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AddEntryScreen(
          kind: EntryKind.meal,
          mess: mess,
          accountsController: AccountsController(accounts),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // Set সকাল +0.5 for the mock member.
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pump();
    // Now the server-side truth: meal already exists today.
    accounts.mealUserIdsValue = {''};

    await tester.scrollUntilVisible(
      find.text('মিল যুক্ত করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('মিল যুক্ত করুন'));
    await tester.pumpAndSettle();

    expect(find.textContaining('একদিনে দুইবার মিল যোগ হবে না'), findsWidgets);
    expect(find.textContaining('কিছু একটা সমস্যা হয়েছে'), findsNothing);
    expect(accounts.addCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('meal edit prefills existing values, not zero', (tester) async {
    const mess = Mess(
      id: 'm1',
      name: 'mess mela',
      code: 'SP5LRG',
      myRole: MessRole.manager,
    );
    final accounts = MockAccountsRepository()..mealUserIdsValue = {'u1'};
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AddEntryScreen(
          kind: EntryKind.meal,
          mess: mess,
          accountsController: AccountsController(accounts),
          messController: MessController(
            MockMessRepository()
              ..memberList.clear()
              ..memberList.addAll(const [
                MessMember(id: 'u1', name: 'Saif', role: MessRole.manager),
              ]),
          ),
          initialMemberId: 'u1',
          editMealEntryId: 'meal-1',
          initialMealValues: const [0.5, 1, 1],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    // Prefilled সকাল 0.5 / দুপুর 1 / রাত 1, total 2.5 — not zeros,
    // and the edited member is not locked.
    expect(find.text('0.5'), findsOneWidget);
    expect(find.text('মোট: 2.5'), findsOneWidget);
    expect(find.text('এই তারিখের মিল তোলা হয়ে গেছে'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('মিল সেভ করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('মিল সেভ করুন'));
    await tester.pumpAndSettle();
    expect(accounts.lastUpdatedMealEntryId, 'meal-1');
    expect(accounts.lastUpdatedMealValues, [0.5, 1, 1]);
    expect(tester.takeException(), isNull);
  });
}
