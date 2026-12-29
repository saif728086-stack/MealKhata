import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/routes/app_routes.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('বাজার tab goes to বাজার ডিউটি, অন্যান্য খরচ stays', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? pushed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        onGenerateRoute: (settings) {
          pushed = settings.name;
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('duty-screen')),
          );
        },
        home: AddEntryScreen(
          kind: EntryKind.expense,
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(MockAccountsRepository()),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // অন্যান্য খরচ form as before.
    expect(find.text('অন্যান্য খরচ'), findsWidgets);
    expect(find.text('খরচ তালিকা'), findsOneWidget);
    await tester.tap(find.text('বাজার'));
    await tester.pumpAndSettle();
    expect(pushed, AppRoutes.duty);
    expect(find.text('duty-screen'), findsOneWidget);
  });
}
