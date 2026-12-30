import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoadedMessRepository extends MockMessRepository {
  @override
  Future<List<Mess>> myMesses() async => const [
    Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager),
  ];

  @override
  Future<Mess?> pendingRequest() async => null;
}

/// Home must fit one phone screen without scrolling (user
/// 2026-12-29, Mess Manager reference): header, month pill,
/// quick actions, summary card and আমার হিসাব all visible.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('home sections fit a 360x800 screen, no scroll', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: MessController(_LoadedMessRepository()),
          accountsController: AccountsController(MockAccountsRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(tester.takeException(), isNull);

    for (final label in ['কুইক অ্যাকশন', 'মেস ব্যালেন্স', 'আমার ব্যালেন্স']) {
      final finder = find.text(label);
      expect(finder, findsWidgets, reason: label);
      final bottom = tester.getBottomRight(finder.first).dy;
      expect(bottom, lessThan(800), reason: '$label bottom=$bottom');
    }
    // সকল মেম্বার heading also reaches the first screen.
    final members = find.textContaining('সকল মেম্বার');
    expect(members, findsWidgets);
    expect(tester.getTopLeft(members.first).dy, lessThan(800));
  });
}
