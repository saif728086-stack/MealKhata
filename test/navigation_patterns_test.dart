import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/unread_counts.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/domain/auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/dashboard/presentation/dashboard_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Signed-in user, like the real dashboard: badge counts
/// exclude rows whose actor is me, so the harness needs a
/// current user id.
class _SignedInAuthRepository extends MockAuthRepository {
  @override
  AuthUser? get restoredUser =>
      const AuthUser(id: 'me', name: 'আমি', email: 'me@example.com');
}

class _LoadedMessRepository extends MockMessRepository {
  @override
  Future<List<Mess>> myMesses() async => const [
    Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager),
  ];

  @override
  Future<Mess?> pendingRequest() async => null;
}

/// Navigation patterns picked 2026-12-30: normal equal-size tab
/// bar with sliding orange glow (2, revised 2026-12-30), re-tap tab scrolls to top (11), tab scroll/state
/// remembered (12), meaningful numeric badges, never a dot
/// (14), ইতিহাস filter chips swipe between categories, and a
/// header chat button that says চ্যাট with its unread count.
void main() {
  final yesterday = DateTime.now().subtract(const Duration(days: 1));

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'chat_last_seen_m1': yesterday.toUtc().toIso8601String(),
      'notifications_last_seen_m1': yesterday.toUtc().toIso8601String(),
    });
  });

  MockAccountsRepository accountsRepo() {
    final now = DateTime.now();
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    return MockAccountsRepository()
      ..notificationRows = [
        MessNotification(
          id: 'n1',
          kind: 'chat_message',
          title: '💬 মেস চ্যাট',
          body: 'hi',
          createdAt: now,
          actorId: 'other',
        ),
        MessNotification(
          id: 'n2',
          kind: 'chat_message',
          title: '💬 মেস চ্যাট',
          body: 'hlw',
          createdAt: now,
          actorId: 'other',
        ),
        MessNotification(
          id: 'n-own-chat',
          kind: 'chat_message',
          title: '💬 মেস চ্যাট',
          body: 'আমার নিজের মেসেজ',
          createdAt: now,
          actorId: 'me',
        ),
        MessNotification(
          id: 'n3',
          kind: 'deposit',
          title: '💰 জমা',
          body: 'জমা',
          createdAt: now,
          actorId: 'other',
        ),
      ]
      ..historyValue = [
        AccountEntry(
          id: 'meal-1',
          table: 'meal_entries',
          title: 'মিল',
          amount: 3,
          date: iso(now),
          memberName: 'rafi',
        ),
        AccountEntry(
          id: 'dep-1',
          table: 'deposits',
          title: 'জমা',
          amount: 1000,
          date: iso(now),
          memberName: 'rafi',
        ),
      ];
  }

  Future<void> pumpDashboard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messRepo = _LoadedMessRepository()
      ..pendingList.add(
        const MessMember(id: 'u9', name: 'new', role: MessRole.member),
      );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: DashboardScreen(
          authController: AuthController(_SignedInAuthRepository()),
          messController: MessController(messRepo),
          accountsController: AccountsController(accountsRepo()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  test('unread counts: first sight badges nothing, label caps', () {
    final now = DateTime.now();
    expect(UnreadCounts.countNewerThan([now], null), 0);
    expect(UnreadCounts.countNewerThan([now], yesterday), 1);
    expect(UnreadCounts.badgeLabel(3), '3');
    expect(UnreadCounts.badgeLabel(150), '99+');
  });

  testWidgets('chat button says চ্যাট with unread count; tabs badge '
      'real counts, not dots', (tester) async {
    await pumpDashboard(tester);

    // Header chat button is spelled out with its unread count.
    expect(find.text('চ্যাট'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    // নোটিফিকেশন badge counts the deposit only (chat rows feed
    // the chat badge, never both).
    expect(find.text('1'), findsWidgets);
    // Every tab carries its label, all the same size:
    // nothing grows or shrinks when selected.
    for (final label in [
      'হোম',
      'ইতিহাস',
      'সাহায্য',
      'নোটিফিকেশন',
      'প্রোফাইল',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    final widths = [
      for (final icon in [
        Icons.home_rounded,
        Icons.history,
        Icons.help_outline,
        Icons.notifications_none,
        Icons.person_outline,
      ])
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.byIcon(icon),
                    matching: find.byType(InkWell),
                  )
                  .last,
            )
            .width,
    ];
    for (final w in widths) {
      expect(w, closeTo(widths.first, 0.6));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('ইতিহাস swipe changes category and the tab remembers '
      'its filter across switches', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.byIcon(Icons.history).last);
    await tester.pumpAndSettle();
    expect(find.text('হিসাবের ইতিহাস'), findsOneWidget);
    expect(find.text('সব হিসাব'), findsOneWidget);

    // Swipe left: সব -> মিল.
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.text('মিল হিসাব'), findsOneWidget);

    // Chip tap jumps to জমা.
    await tester.tap(find.text('জমা').first);
    await tester.pumpAndSettle();
    expect(find.text('জমা হিসাব'), findsOneWidget);

    // Away to হোম and back: জমা filter is still selected.
    await tester.tap(find.byIcon(Icons.home_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.history).last);
    await tester.pumpAndSettle();
    expect(find.text('জমা হিসাব'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('re-tapping the current tab scrolls it to top', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    expect(find.text('সাহায্য'), findsWidgets);

    // Scroll the help list down.
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    final scrolled = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .where((s) => s.position.pixels > 0)
        .toList();
    expect(scrolled, isNotEmpty);

    // Re-tap সাহায্য: back to the top.
    await tester.tap(find.byIcon(Icons.help_outline));
    await tester.pumpAndSettle();
    final stillScrolled = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .where((s) => s.position.pixels > 0);
    expect(stillScrolled, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
