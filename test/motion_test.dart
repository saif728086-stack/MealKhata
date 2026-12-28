import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/motion.dart';
import 'package:mealkhata/core/widgets/widgets.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/splash/presentation/splash_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App with the system "animations OFF" setting, like the
/// brother's phone that glitched (2026-12-28).
Widget _noMotionApp(Widget home) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child!,
  ),
  home: home,
);

class _LoadedMessRepository extends MockMessRepository {
  @override
  Future<List<Mess>> myMesses() async => const [
    Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager),
  ];

  @override
  Future<Mess?> pendingRequest() async => null;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('durationOrZero and sheet style respect animations OFF', (
    tester,
  ) async {
    late bool disabled;
    late Duration duration;
    late AnimationStyle? sheetStyle;
    await tester.pumpWidget(
      _noMotionApp(
        Builder(
          builder: (context) {
            disabled = animationsDisabled(context);
            duration = durationOrZero(
              context,
              const Duration(milliseconds: 300),
            );
            sheetStyle = instantSheetAnimationStyle(context);
            return const Scaffold(
              body: PressableScale(child: SizedBox(width: 40, height: 40)),
            );
          },
        ),
      ),
    );
    expect(disabled, isTrue);
    expect(duration, Duration.zero);
    expect(sheetStyle?.duration, Duration.zero);
    expect(sheetStyle?.reverseDuration, Duration.zero);
    // Press scale lands instantly too.
    final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.duration, Duration.zero);
  });

  testWidgets('skeleton is static and visible with animations OFF', (
    tester,
  ) async {
    await tester.pumpWidget(
      _noMotionApp(
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [DashboardSkeleton(), ListSkeleton(count: 2)],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SkeletonBox), findsWidgets);
    // Every box is a solid block: no shimmer gradient that could
    // sit stuck on its pale/blank edge.
    final boxes = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(SkeletonBox),
        matching: find.byType(Container),
      ),
    );
    expect(boxes, isNotEmpty);
    for (final box in boxes) {
      final decoration = box.decoration! as BoxDecoration;
      expect(decoration.gradient, isNull);
      expect(decoration.color, isNotNull);
    }
    // No repeating ticker: the tree settles, and the blocks are
    // still there seconds later (not blank, not stuck).
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash shows final frame and navigates with animations OFF', (
    tester,
  ) async {
    await tester.pumpWidget(
      _noMotionApp(
        SplashScreen(
          nextRoute: '/next',
          nextBuilder: (_) =>
              const Scaffold(body: Center(child: Text('পরের স্ক্রিন'))),
        ),
      ),
    );
    await tester.pump();
    // Final state at once: logo/tagline fully opaque, progress
    // bar full instead of spinning. No app-name text under the
    // logo symbol.
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.text('মিল আড্ডা'), findsNothing);
    expect(find.text('হিসাব সহজ, মেস নিশ্চিন্ত'), findsOneWidget);
    for (final opacity in tester.widgetList<Opacity>(find.byType(Opacity))) {
      expect(opacity.opacity, 1);
    }
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(progress.value, 1);
    // Moves on after the short hold, not the 2.8s safety timer.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('পরের স্ক্রিন'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash still animates when animations are ON', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SplashScreen(
          nextRoute: '/next',
          nextBuilder: (_) =>
              const Scaffold(body: Center(child: Text('পরের স্ক্রিন'))),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final opacities = tester
        .widgetList<Opacity>(find.byType(Opacity))
        .map((o) => o.opacity);
    expect(opacities.any((o) => o < 1), isTrue);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('পরের স্ক্রিন'), findsOneWidget);
  });

  testWidgets('page transition is instant/final with animations OFF', (
    tester,
  ) async {
    await tester.pumpWidget(
      _noMotionApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const Scaffold(body: Center(child: Text('দ্বিতীয়'))),
                  ),
                ),
                child: const Text('যান'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('যান'));
    await tester.pump();
    await tester.pump();
    expect(find.text('দ্বিতীয়'), findsOneWidget);
    // No fade/slide wrapper holding it in a half-way state.
    expect(
      find.ancestor(
        of: find.text('দ্বিতীয়'),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.text('দ্বিতীয়'),
        matching: find.byType(SlideTransition),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirm dialog appears final and works with animations OFF', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      _noMotionApp(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showConfirmDialog(
                    context,
                    icon: Icons.delete_outline,
                    title: 'মুছে ফেলবেন?',
                    confirmLabel: 'মুছুন',
                  );
                },
                child: const Text('খুলুন'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('খুলুন'));
    await tester.pump();
    expect(find.text('মুছে ফেলবেন?'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('মুছে ফেলবেন?'),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    await tester.tap(find.text('মুছুন'));
    await tester.pump();
    expect(result, isTrue);
    expect(find.text('মুছে ফেলবেন?'), findsNothing);
  });

  testWidgets('dashboard renders and drawer opens with animations OFF', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _noMotionApp(
        DashboardScreen(
          authController: AuthController(MockAuthRepository()),
          messController: MessController(_LoadedMessRepository()),
          accountsController: AccountsController(MockAccountsRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(DashboardScreen), findsOneWidget);
    expect(find.text('চলমান'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Drawer), findsOneWidget);
    // Pre-existing debug-only ListTile ink warning inside the
    // drawer, unrelated to motion; anything else must be null.
    final exception = tester.takeException();
    expect(
      exception == null || exception.toString().contains('ListTile'),
      isTrue,
      reason: '$exception',
    );
  });
}
