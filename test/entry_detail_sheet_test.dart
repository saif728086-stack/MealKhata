import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/widgets/widgets.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/detailed_account_screen.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('detail sheet shows every row and closes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showEntryDetailSheet(
                context,
                title: 'বাজারের বিবরণ',
                icon: Icons.shopping_basket_outlined,
                rows: const [
                  (label: 'খরচের পরিমাণ', value: '3000 ৳'),
                  (label: 'বাজারকারী', value: 'rafi'),
                  (label: 'নোট', value: ''),
                ],
              ),
              child: const Text('খুলুন'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('খুলুন'));
    await tester.pumpAndSettle();
    expect(find.text('বাজারের বিবরণ'), findsOneWidget);
    expect(find.text('3000 ৳'), findsOneWidget);
    expect(find.text('rafi'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    await tester.tap(find.text('বন্ধ করুন'));
    await tester.pumpAndSettle();
    expect(find.text('বাজারের বিবরণ'), findsNothing);
  });

  testWidgets('tapping detailed bazar card opens its detail', (tester) async {
    final now = DateTime.now();
    final accounts = MockAccountsRepository()
      ..detailedValue = DetailedMonth(
        bazars: [
          BazarEntry(
            id: 'b1',
            buyerId: 'u1',
            buyerName: 'rafi',
            amount: 3000,
            date: now,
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
    await tester.tap(find.text('মিলের খরচ'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('খরচের পরিমাণ: 3000'));
    await tester.pumpAndSettle();
    expect(find.text('বাজারের বিবরণ'), findsOneWidget);
    expect(find.text('3000 ৳'), findsOneWidget);
    expect(find.text('rafi'), findsOneWidget);
  });

  testWidgets('tapping history card opens its detail', (tester) async {
    final accounts = MockAccountsRepository()
      ..historyValue = const [
        AccountEntry(
          id: 'd1',
          table: 'deposits',
          title: 'জমা',
          amount: 3000,
          date: '2026-12-29',
          memberName: 'soikot',
        ),
        AccountEntry(
          id: 'm1',
          table: 'meal_entries',
          title: 'মিল',
          amount: 2.5,
          date: '2026-12-29',
          memberName: 'rafi',
          breakfast: 0.5,
          lunch: 1,
          dinner: 1,
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: HistoryScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(accounts),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('জমা — soikot'));
    await tester.pumpAndSettle();
    expect(find.text('জমা হিসাবের বিবরণ'), findsOneWidget);
    expect(find.text('3000 ৳'), findsWidgets);
    expect(find.text('soikot'), findsWidgets);
    await tester.tap(find.text('বন্ধ করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('মিল — rafi'));
    await tester.pumpAndSettle();
    expect(find.text('সকাল'), findsOneWidget);
    expect(find.text('0.5'), findsOneWidget);
    expect(find.text('দুপুর'), findsOneWidget);
    expect(find.text('রাত'), findsOneWidget);
    expect(find.text('মোট মিল'), findsOneWidget);
  });
}
