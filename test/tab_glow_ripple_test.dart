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

/// Bottom-nav tap feedback (2026-12-30): no white
/// splash/highlight shadow on a tab tap — the sliding
/// orange glow pill is the only feedback, and it rests
/// exactly centred on the selected tab slot, even after
/// rapid taps.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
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
  }

  Finder tabInkWell(IconData icon) =>
      find.ancestor(of: find.byIcon(icon), matching: find.byType(InkWell)).last;

  void expectPillCentredOn(WidgetTester tester, IconData icon) {
    final pill = find.byKey(const ValueKey('nav-glow-pill'));
    expect(pill, findsOneWidget);
    final pillRect = tester.getRect(pill);
    final tabRect = tester.getRect(tabInkWell(icon));
    expect(
      pillRect.center.dx,
      closeTo(tabRect.center.dx, 0.6),
      reason: 'glow pill must rest centred on the selected tab',
    );
    // Pill sits inside its slot with the 1px inset each side
    // (widened 2026-12-31 so নোটিফিকেশন fits inside it).
    expect(pillRect.width, closeTo(tabRect.width - 2, 0.6));
    expect(pillRect.left, closeTo(tabRect.left + 1, 0.6));
  }

  /// The selected label must lie fully inside the orange
  /// pill — নোটিফিকেশন used to spill past both edges and
  /// its white ends vanished on the cream bar.
  void expectLabelInsidePill(WidgetTester tester, String label) {
    final pillRect = tester.getRect(
      find.byKey(const ValueKey('nav-glow-pill')),
    );
    final labelRect = tester.getRect(find.text(label).last);
    expect(
      labelRect.left,
      greaterThanOrEqualTo(pillRect.left),
      reason: '$label left edge inside pill',
    );
    expect(
      labelRect.right,
      lessThanOrEqualTo(pillRect.right),
      reason: '$label right edge inside pill',
    );
  }

  testWidgets('tab tap has no white ripple; glow pill rests '
      'centred on each selected tab', (tester) async {
    await pumpDashboard(tester);
    expectPillCentredOn(tester, Icons.home_rounded);
    expectLabelInsidePill(tester, 'হোম');
    // Every tab InkWell: splash/highlight/hover/focus all
    // transparent, so a tap shows no white shadow/ripple.
    for (final icon in [
      Icons.home_rounded,
      Icons.history,
      Icons.help_outline,
      Icons.notifications_none,
      Icons.person_outline,
    ]) {
      final inkWell = tester.widget<InkWell>(tabInkWell(icon));
      expect(inkWell.splashColor, Colors.transparent, reason: '$icon');
      expect(inkWell.highlightColor, Colors.transparent, reason: '$icon');
      expect(inkWell.hoverColor, Colors.transparent, reason: '$icon');
      expect(inkWell.focusColor, Colors.transparent, reason: '$icon');
    }

    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expectPillCentredOn(tester, Icons.help_outline);
    expectLabelInsidePill(tester, 'সাহায্য');
    expect(find.text('সাহায্য'), findsWidgets);

    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    expectPillCentredOn(tester, Icons.person_outline);
    expectLabelInsidePill(tester, 'প্রোফাইল');

    await tester.tap(find.byIcon(Icons.notifications_none));
    await tester.pumpAndSettle();
    expectPillCentredOn(tester, Icons.notifications_none);
    expectLabelInsidePill(tester, 'নোটিফিকেশন');

    await tester.tap(find.byIcon(Icons.history).last);
    await tester.pumpAndSettle();
    expectPillCentredOn(tester, Icons.history);
    expectLabelInsidePill(tester, 'ইতিহাস');
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid tab taps never strand the pill between slots', (
    tester,
  ) async {
    await pumpDashboard(tester);
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.tap(find.byIcon(Icons.history).last);
    await tester.pump(const Duration(milliseconds: 90));
    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expectPillCentredOn(tester, Icons.help_outline);
    expect(tester.takeException(), isNull);
  });
}
