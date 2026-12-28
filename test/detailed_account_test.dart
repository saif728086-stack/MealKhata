import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/detailed_account_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('detailed account tabs show real rows', (tester) async {
    final now = DateTime.now();
    final accounts = MockAccountsRepository()
      ..detailedValue = DetailedMonth(
        meals: [
          MealDayEntry(
            id: 'm1',
            userId: 'u1',
            name: 'Saif',
            date: now,
            breakfast: 1,
            quantity: 1,
          ),
        ],
        deposits: [
          DepositEntry(
            id: 'd1',
            userId: 'u1',
            name: 'Saif',
            amount: 3000,
            date: now,
          ),
        ],
        bazars: [
          BazarEntry(
            id: 'b1',
            buyerId: 'u1',
            buyerName: 'Saif',
            amount: 1000,
            date: now,
            note: 'চাল, তেল',
          ),
        ],
        expenses: [
          ExpenseEntry(
            id: 'e1',
            amount: 500,
            category: 'Net bill',
            date: now,
            shareUserIds: const ['u1', 'u2'],
            shareNames: const ['Saif', 'Rafi'],
          ),
          ExpenseEntry(
            id: 'e2',
            amount: 200,
            category: 'Gas',
            date: now,
            shareUserIds: const ['u1'],
            shareNames: const ['Saif'],
          ),
        ],
      );

    await tester.pumpWidget(
      MaterialApp(
        home: DetailedAccountScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(accounts),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('মাসের হিসাব'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('মিলের তালিকা'), findsOneWidget);
    expect(find.text('সর্বমোট মিল'), findsOneWidget);
    expect(find.textContaining('সকাল'), findsWidgets);

    await tester.tap(find.text('জমা টাকার তালিকা'));
    await tester.pumpAndSettle();
    expect(find.textContaining('নাম: Saif'), findsOneWidget);
    expect(find.textContaining('টাকার পরিমাণ: 3000'), findsOneWidget);
    expect(find.textContaining('3000.00'), findsNothing);

    await tester.tap(find.text('মিলের খরচ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('বাজারকারী: Saif'), findsOneWidget);

    await tester.ensureVisible(find.text('যৌথ অন্যান্য খরচ'));
    await tester.tap(find.text('যৌথ অন্যান্য খরচ'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('2 জন মেম্বারের মধ্যে ভাগ হয়েছে'),
      findsOneWidget,
    );

    await tester.tap(find.text('একক অন্যান্য খরচ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gas'), findsOneWidget);
  });

  testWidgets('empty tab shows add button for manager', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DetailedAccountScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(MockAccountsRepository()),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('এই মাসে কোনো মিল উঠানো হয়নি'), findsOneWidget);
    expect(find.text('যুক্ত করুন'), findsOneWidget);
  });
}
