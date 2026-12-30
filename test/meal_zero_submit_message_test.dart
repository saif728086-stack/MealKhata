import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('meal zero submit shows message, saves nothing', (tester) async {
    const mess = Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager);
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

    await tester.scrollUntilVisible(
      find.text('মিল যুক্ত করুন'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('মিল যুক্ত করুন'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Reason under button + snackbar message both visible.
    expect(find.text('অন্তত একজনের মিল বসিয়ে তারপর যোগ করুন'), findsWidgets);
    expect(accounts.addCalls, 0);
    expect(tester.takeException(), isNull);
  });
}
