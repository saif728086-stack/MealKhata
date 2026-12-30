import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_colors.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

/// নতুন মাস শুরু highlight (Rayhan, 2026-12-31): the
/// month_started card must stand out in the feed —
/// highlighted background, orange border, নতুন মাস badge —
/// while other cards stay plain white.
void main() {
  testWidgets('month_started card is highlighted with badge', (tester) async {
    final repo = MockAccountsRepository()
      ..notificationRows = [
        MessNotification(
          id: 'n1',
          kind: 'month_started',
          title: 'নতুন মাস শুরু হয়েছে',
          body: 'Future engineer-এর নতুন মাসের হিসাব শুরু হয়েছে।',
          createdAt: DateTime(2026, 12, 30, 15, 27),
        ),
        MessNotification(
          id: 'n2',
          kind: 'meal',
          title: 'মিল যোগ হয়েছে',
          body: 'rafi-এর মিল যোগ হয়েছে।',
          createdAt: DateTime(2026, 12, 30, 14),
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: NotificationsScreen(
          mess: const Mess(id: 'm1', name: 'Future engineer'),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('notification-month-started'));
    expect(card, findsOneWidget);
    final decoration =
        tester.widget<Container>(card).decoration! as BoxDecoration;
    expect(decoration.color, AppColors.primarySoft);
    expect(decoration.border, isNotNull);
    // Badge + footer kind label, both on the highlighted
    // card; the plain meal card carries neither.
    expect(
      find.descendant(of: card, matching: find.text('নতুন মাস')),
      findsNWidgets(2),
    );
    expect(find.text('নতুন মাস'), findsNWidgets(2));
  });
}
