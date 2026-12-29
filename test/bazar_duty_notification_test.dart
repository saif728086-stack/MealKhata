import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_colors.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/domain/notification_display.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';
import 'package:mealkhata/features/dashboard/presentation/bazar_duty_banner.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

MessNotification row({
  String kind = 'meal_request_decided',
  String? type,
  String title = '',
  String body = '',
}) => MessNotification(
  id: 'n-$title',
  kind: kind,
  type: type,
  title: title,
  body: body,
  createdAt: DateTime(2026, 12, 28, 20, 30),
);

void main() {
  group('mealRequestDecision', () {
    test('approved title/body from decide_meal_request', () {
      expect(
        mealRequestDecisionOf(
          row(
            title: 'মিল রিকুয়েস্ট অনুমোদিত',
            body:
                '28 Dec 2026 তারিখে মিল চালু করার রিকুয়েস্ট '
                'অনুমোদন হয়েছে।',
          ),
        ),
        MealRequestDecision.approved,
      );
    });

    test('rejected title/body from decide_meal_request', () {
      expect(
        mealRequestDecisionOf(
          row(
            title: 'মিল রিকুয়েস্ট বাতিল',
            body:
                '28 Dec 2026 তারিখে মিল চালু করার রিকুয়েস্ট '
                'বাতিল হয়েছে।',
          ),
        ),
        MealRequestDecision.rejected,
      );
    });

    test('প্রত্যাখ্যান wording is rejected', () {
      expect(
        mealRequestDecision('মিল রিকুয়েস্ট প্রত্যাখ্যান করা হয়েছে', ''),
        MealRequestDecision.rejected,
      );
    });

    test('title wins over a body mentioning the other outcome', () {
      // Approving a meal-off request must not read as rejected.
      expect(
        mealRequestDecision(
          'মিল রিকুয়েস্ট অনুমোদিত',
          'মিল বন্ধ করার রিকুয়েস্ট অনুমোদন হয়েছে।',
        ),
        MealRequestDecision.approved,
      );
    });

    test('generic decided text stays unknown, never a guessed tick', () {
      expect(
        mealRequestDecisionOf(
          row(
            title: 'মিল রিকুয়েস্টের সিদ্ধান্ত হয়েছে',
            body: 'সিদ্ধান্ত হয়েছে।',
          ),
        ),
        MealRequestDecision.unknown,
      );
    });
  });

  group('bazar_duty notification kind', () {
    test('known kind with label and title', () {
      expect(knownNotificationKinds, contains('bazar_duty'));
      expect(notificationKindLabel('bazar_duty'), 'বাজার ডিউটি');
      expect(
        notificationTitleForKind('bazar_duty'),
        '🛒 বাজার ডিউটি দেওয়া হয়েছে',
      );
      expect(effectiveNotificationKind('notice', 'bazar_duty'), 'bazar_duty');
    });

    test('good duty row passes through unchanged', () {
      final good = row(
        kind: 'bazar_duty',
        title: 'আজ আপনার বাজার আছে',
        body: '28 ডিসেম্বর 2026 তারিখে আপনার বাজার ডিউটি।',
      );
      final out = normalizeNotification(good);
      expect(out.kind, 'bazar_duty');
      expect(out.title, '🛒 ${good.title}');
      expect(out.body, good.body);
    });
  });

  testWidgets('feed: rejected is a red cross, approved a green tick, '
      'duty a basket', (tester) async {
    final repo = MockAccountsRepository()
      ..notificationRows = [
        row(
          title: 'মিল রিকুয়েস্ট বাতিল',
          body: '28 Dec 2026 তারিখে মিল চালু করার রিকুয়েস্ট বাতিল হয়েছে।',
        ),
        row(
          title: 'মিল রিকুয়েস্ট অনুমোদিত',
          body: '28 Dec 2026 তারিখে মিল চালু করার রিকুয়েস্ট অনুমোদন হয়েছে।',
        ),
        row(
          kind: 'bazar_duty',
          title: 'আজ আপনার বাজার আছে',
          body: '28 ডিসেম্বর 2026 তারিখে আপনার বাজার ডিউটি।',
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          mess: const Mess(id: 'm1', name: 'টেস্ট মেস'),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cross = tester.widget<Icon>(find.byIcon(Icons.cancel));
    expect(cross.color, AppColors.error);
    final tick = tester.widget<Icon>(find.byIcon(Icons.check_circle));
    expect(tick.color, AppColors.success);
    // The old shared tick must not appear for either decision.
    expect(find.byIcon(Icons.task_alt_outlined), findsNothing);
    expect(find.byIcon(Icons.shopping_basket_outlined), findsOneWidget);
    expect(find.text('বাজার ডিউটি'), findsOneWidget);
  });

  group('BazarDutyBanner', () {
    final today = DateTime(2026, 12, 28);
    BazarDuty duty(String userId, String name, {String? note}) => BazarDuty(
      id: 'd-$userId',
      userId: userId,
      date: today,
      name: name,
      note: note,
    );

    Future<void> pump(
      WidgetTester tester,
      List<BazarDuty> duties,
      String? me,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BazarDutyBanner(duties: duties, currentUserId: me),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('assignee sees the big আজ আপনার বাজার আছে card with date', (
      tester,
    ) async {
      await pump(tester, [duty('me', 'রায়হান', note: 'মাছ আনবেন')], 'me');
      expect(find.text('আজ আপনার বাজার আছে'), findsOneWidget);
      expect(find.text('28 ডিসেম্বর 2026'), findsOneWidget);
      expect(find.text('মাছ আনবেন'), findsOneWidget);
      expect(find.byIcon(Icons.shopping_basket_outlined), findsOneWidget);
    });

    testWidgets('others see only the small আজ বাজার line', (tester) async {
      await pump(tester, [duty('u2', 'রাতুল')], 'me');
      expect(find.text('আজ বাজার: রাতুল'), findsOneWidget);
      expect(find.text('আজ আপনার বাজার আছে'), findsNothing);
    });

    testWidgets('no duty today means no banner', (tester) async {
      await pump(tester, const [], 'me');
      expect(find.textContaining('বাজার'), findsNothing);
      expect(find.byIcon(Icons.shopping_basket_outlined), findsNothing);
    });

    testWidgets('controller loads today duties through the repository', (
      tester,
    ) async {
      final repo = MockAccountsRepository()
        ..bazarDutyRows = [duty('me', 'রায়হান')];
      final controller = AccountsController(repo);
      await controller.loadTodayBazarDuties('m1');
      expect(repo.lastBazarDutyMessId, 'm1');
      expect(controller.todayBazarDuties, hasLength(1));
      expect(controller.todayBazarDuties.single.userId, 'me');
    });
  });
}
