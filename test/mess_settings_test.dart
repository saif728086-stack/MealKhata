import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/manager_panel_screen.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/mess/presentation/meal_request_screen.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('mess settings: name, currency, info, orange save', (
    tester,
  ) async {
    final messRepo = MockMessRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ManagerPanelScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
            currency: '৳',
          ),
          accountsController: AccountsController(MockAccountsRepository()),
          messController: MessController(messRepo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('মেস সেটিংস'), findsOneWidget);
    expect(find.text('মেসের নাম'), findsOneWidget);
    expect(find.text('mess mela'), findsWidgets);
    expect(find.text('মুদ্রা'), findsOneWidget);
    expect(find.text('৳ টাকা'), findsOneWidget);
    expect(find.text('মিল রিকোয়েস্ট শেষ সময়'), findsNothing);
    expect(find.textContaining('শুধু ম্যানেজার সেটিংস'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('পরিবর্তন করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('পরিবর্তন করুন'));
    await tester.pumpAndSettle();

    expect(messRepo.lastMessSettings, {'name': 'mess mela', 'currency': '৳'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('meal request note text field saves note', (tester) async {
    final messRepo = MockMessRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MealRequestScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.member,
          ),
          controller: MessController(messRepo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('নোট লিখুন (ঐচ্ছিক)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('নোট লিখুন (ঐচ্ছিক)'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'বাড়ি যাবো, মিল বন্ধ থাকবে',
    );
    await tester.scrollUntilVisible(
      find.text('রিকুয়েস্ট পাঠান'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('রিকুয়েস্ট পাঠান'));
    await tester.pumpAndSettle();
    expect(messRepo.mealRequestList.single.note, 'বাড়ি যাবো, মিল বন্ধ থাকবে');
    await tester.scrollUntilVisible(
      find.textContaining('নোট: বাড়ি যাবো'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('নোট: বাড়ি যাবো'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('new month sheet with balance transfer option', (tester) async {
    final messRepo = MockMessRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: ManagerPanelScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(
            MockAccountsRepository()
              ..periodsValue = [
                AccountingPeriod(
                  id: 'p1',
                  startDate: DateTime(2026, 12, 1),
                  status: 'closed',
                ),
              ],
          ),
          messController: MessController(messRepo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('নতুন মাস শুরু করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('নতুন মাস শুরু করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('নতুন মাস শুরু করুন'));
    await tester.pumpAndSettle();

    expect(find.text('ব্যালান্স ট্রান্সফার'), findsOneWidget);
    expect(find.text('ব্যালান্স ট্রান্সফার করুন'), findsOneWidget);
    expect(find.text('ব্যালান্স ছাড়া শুরু করুন'), findsOneWidget);

    // Default = transfer; confirm with the orange button.
    await tester.tap(find.text('নতুন মাস শুরু করুন').last);
    await tester.pumpAndSettle();
    expect(messRepo.startPeriodCalls, 1);
    expect(messRepo.lastTransferBalance, isTrue);
    expect(tester.takeException(), isNull);
  });
}
