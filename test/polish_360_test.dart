import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/auth/presentation/forgot_password_screen.dart';
import 'package:mealkhata/features/auth/presentation/login_screen.dart';
import 'package:mealkhata/features/auth/presentation/register_screen.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/accounts/presentation/detailed_account_screen.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/create_mess_screen.dart';
import 'package:mealkhata/features/mess/presentation/join_mess_screen.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/my_mess_screen.dart';

/// Small-phone (360px) overflow guard for the main screens.
void main() {
  Future<void> pump360(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: screen,
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final exception = tester.takeException();
    if (exception is FlutterError) {
      fail(exception.diagnostics.map((d) => d.toStringDeep()).join('\n'));
    }
    expect(exception, isNull);
  }

  testWidgets('login fits 360px', (tester) async {
    await pump360(
      tester,
      LoginScreen(controller: AuthController(MockAuthRepository())),
    );
  });

  testWidgets('register fits 360px', (tester) async {
    await pump360(
      tester,
      RegisterScreen(controller: AuthController(MockAuthRepository())),
    );
  });

  testWidgets('forgot password fits 360px', (tester) async {
    await pump360(
      tester,
      ForgotPasswordScreen(controller: AuthController(MockAuthRepository())),
    );
  });

  testWidgets('help fits 360px', (tester) async {
    await pump360(tester, const HelpScreen());
  });

  testWidgets('my mess empty fits 360px', (tester) async {
    await pump360(
      tester,
      MyMessScreen(controller: MessController(MockMessRepository())),
    );
  });

  testWidgets('create and join fit 360px', (tester) async {
    final controller = MessController(MockMessRepository());
    await pump360(tester, CreateMessScreen(controller: controller));
    await pump360(tester, JoinMessScreen(controller: controller));
  });

  testWidgets('dashboard empty fits 360px', (tester) async {
    await pump360(
      tester,
      DashboardScreen(
        authController: AuthController(MockAuthRepository()),
        messController: MessController(MockMessRepository()),
        accountsController: AccountsController(MockAccountsRepository()),
      ),
    );
  });

  testWidgets('entry detailed history report fit 360px', (tester) async {
    const mess = Mess(
      id: 'm1',
      name: 'mess mela',
      code: 'SP5LRG',
      myRole: MessRole.manager,
    );
    final accounts = AccountsController(MockAccountsRepository());
    final messes = MessController(MockMessRepository());
    for (final kind in EntryKind.values) {
      await pump360(
        tester,
        AddEntryScreen(
          kind: kind,
          mess: mess,
          accountsController: accounts,
          messController: messes,
        ),
      );
    }
    await pump360(
      tester,
      DetailedAccountScreen(
        mess: mess,
        accountsController: accounts,
        messController: messes,
      ),
    );
    await pump360(
      tester,
      HistoryScreen(mess: mess, accountsController: accounts),
    );
    await pump360(
      tester,
      ReportScreen(mess: mess, accountsController: accounts),
    );
  });
}
