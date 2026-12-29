import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/domain/notification_display.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

MessNotification row({
  String kind = 'notice',
  String? type,
  String title = '',
  String body = '',
  String? actorName,
}) => MessNotification(
  id: 'n1',
  kind: kind,
  type: type,
  title: title,
  body: body,
  createdAt: DateTime(2026, 12, 28, 20, 30),
  actorName: actorName,
);

void main() {
  group('effectiveNotificationKind', () {
    test('meaningful kind wins over notice type', () {
      expect(effectiveNotificationKind('deposit', 'notice'), 'deposit');
    });

    test('notice kind falls back to meaningful type', () {
      expect(effectiveNotificationKind('notice', 'bazar'), 'bazar');
    });

    test('genuine notice stays notice', () {
      expect(effectiveNotificationKind('notice', 'notice'), 'notice');
      expect(effectiveNotificationKind(null, null), 'notice');
    });
  });

  group('normalizeNotification', () {
    test('good row is unchanged', () {
      final good = row(
        kind: 'deposit',
        type: 'notice',
        title: 'টাকা জমা হয়েছে',
        body: 'রায়হান-এর নামে 3000 টাকা জমা হয়েছে (28 ডিসেম্বর 2026)।',
      );
      final out = normalizeNotification(good);
      expect(out.kind, 'deposit');
      expect(out.title, '💰 ${good.title}');
      expect(out.body, good.body);
    });

    test('ISO date title + amount body, kind from type', () {
      final out = normalizeNotification(
        row(
          kind: 'notice',
          type: 'deposit',
          title: '2026-12-28',
          body: '৳3000.00',
        ),
      );
      expect(out.kind, 'deposit');
      expect(out.title, '💰 টাকা জমা করা হয়েছে');
      expect(out.body, '3000 টাকা জমা হয়েছে (28 ডিসেম্বর 2026)।');
    });

    test('amount title + ISO date body, unknown kind', () {
      final out = normalizeNotification(
        row(title: '৳3000.00', body: '2026-12-28'),
      );
      expect(out.kind, 'notice');
      expect(out.title, '📢 নোটিশ');
      expect(out.body, '3000 টাকার হিসাব যোগ হয়েছে (28 ডিসেম্বর 2026)।');
    });

    test('amount-only title with bazar kind', () {
      final out = normalizeNotification(
        row(kind: 'bazar', title: '1250.50', body: '1250.50'),
      );
      expect(out.title, '🛒 বাজার খরচ যুক্ত করা হয়েছে');
      expect(out.body, '1250.5 টাকা বাজার খরচ যোগ হয়েছে।');
    });

    test('meal quantity title composes meal body', () {
      final out = normalizeNotification(
        row(kind: 'notice', type: 'meal', title: '2026-12-28', body: '2.00'),
      );
      expect(out.kind, 'meal');
      expect(out.title, '🍔🍛 মিল যুক্ত করা হয়েছে');
      expect(out.body, '2 মিল যোগ হয়েছে (28 ডিসেম্বর 2026)।');
    });

    test('expense date title, readable body keeps its text + date', () {
      final out = normalizeNotification(
        row(
          kind: 'expense',
          title: '2026-12-28',
          body: 'বিদ্যুৎ খাতে 800 টাকা খরচ যোগ হয়েছে।',
        ),
      );
      expect(out.title, '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে');
      expect(
        out.body,
        'বিদ্যুৎ খাতে 800 টাকা খরচ যোগ হয়েছে। (28 ডিসেম্বর 2026)',
      );
    });

    test('good title with amount-only body composes body', () {
      final out = normalizeNotification(
        row(kind: 'deposit', title: 'টাকা জমা হয়েছে', body: '৳500.00'),
      );
      expect(out.title, '💰 টাকা জমা হয়েছে');
      expect(out.body, '500 টাকা জমা হয়েছে।');
    });

    test('normalising twice is a no-op', () {
      final once = normalizeNotification(
        row(
          kind: 'notice',
          type: 'deposit',
          title: '2026-12-28',
          body: '৳3000.00',
        ),
      );
      final twice = normalizeNotification(once);
      expect(twice.kind, once.kind);
      expect(twice.title, once.title);
      expect(twice.body, once.body);
    });

    test('row map with actor name', () {
      final out = normalizeNotificationRow({
        'id': 'n9',
        'kind': 'notice',
        'type': 'deposit',
        'title': '2026-12-28',
        'body': '৳3000.00',
        'created_at': '2026-12-28T14:30:00Z',
        'actor_id': 'u1',
        'actor_name': 'রায়হান',
      });
      expect(out.kind, 'deposit');
      expect(out.actorName, 'রায়হান');
    });
  });

  group('parseNotificationDetail', () {
    test('deposit: who, amount, date, note from body', () {
      final detail = parseNotificationDetail(
        row(
          kind: 'deposit',
          title: 'টাকা জমা হয়েছে',
          body:
              'রায়হান-এর নামে 3000 টাকা জমা হয়েছে '
              '(28 ডিসেম্বর 2026)। নোট: বিকাশে দিয়েছেন',
        ),
      );
      expect(detail.kindLabel, 'জমা');
      expect(detail.who, 'রায়হান');
      expect(detail.amountText, '3000 টাকা');
      expect(detail.dateText, '28 ডিসেম্বর 2026');
      expect(detail.note, 'বিকাশে দিয়েছেন');
    });

    test('actor name wins over parsed who', () {
      final detail = parseNotificationDetail(
        row(
          kind: 'bazar',
          title: 'বাজার খরচ যোগ হয়েছে',
          body: '500 টাকা বাজার খরচ যোগ হয়েছে (28 Dec 2026)। বিবরণ: চাল, ডাল',
          actorName: 'করিম',
        ),
      );
      expect(detail.who, 'করিম');
      expect(detail.amountText, '500 টাকা');
      expect(detail.dateText, '28 ডিসেম্বর 2026');
      expect(detail.note, 'চাল, ডাল');
    });

    test('expense category and meal quantity', () {
      final expense = parseNotificationDetail(
        row(
          kind: 'expense',
          title: 'অন্যান্য খরচ যোগ হয়েছে',
          body: 'বিদ্যুৎ খাতে 800 টাকা খরচ যোগ হয়েছে (28 ডিসেম্বর 2026)।',
        ),
      );
      expect(expense.category, 'বিদ্যুৎ');
      expect(expense.amountText, '800 টাকা');

      final meal = parseNotificationDetail(
        row(
          kind: 'meal',
          title: 'মিল যোগ হয়েছে',
          body: 'রায়হান-এর 2.5 মিল যোগ হয়েছে (28 ডিসেম্বর 2026)।',
        ),
      );
      expect(meal.who, 'রায়হান');
      expect(meal.amountLabel, 'মিলের পরিমাণ');
      expect(meal.amountText, '2.5 মিল');
    });

    test('bad legacy row still gives a readable detail', () {
      final detail = parseNotificationDetail(
        row(
          kind: 'notice',
          type: 'deposit',
          title: '2026-12-28',
          body: '৳3000.00',
        ),
      );
      expect(detail.title, '💰 টাকা জমা করা হয়েছে');
      expect(detail.kindLabel, 'জমা');
      expect(detail.amountText, '3000 টাকা');
      expect(detail.dateText, '28 ডিসেম্বর 2026');
    });
  });

  testWidgets('tap on a notification card opens the detail sheet', (
    tester,
  ) async {
    final repo = MockAccountsRepository()
      ..notificationRows = [
        row(
          kind: 'notice',
          type: 'deposit',
          title: '2026-12-28',
          body: '৳3000.00',
          actorName: 'রায়হান',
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

    // Card shows the repaired title/body, not the raw date.
    expect(find.text('💰 টাকা জমা করা হয়েছে'), findsOneWidget);
    expect(find.text('2026-12-28'), findsNothing);
    expect(find.text('জমা'), findsOneWidget);

    await tester.tap(find.text('💰 টাকা জমা করা হয়েছে'));
    await tester.pumpAndSettle();

    expect(find.text('ধরন'), findsOneWidget);
    expect(find.text('কে'), findsOneWidget);
    expect(find.text('রায়হান'), findsOneWidget);
    expect(find.text('পরিমাণ'), findsOneWidget);
    expect(find.text('3000 টাকা'), findsOneWidget);
    expect(find.text('তারিখ'), findsOneWidget);
    expect(find.text('28 ডিসেম্বর 2026'), findsOneWidget);
    expect(find.text('বিবরণ'), findsOneWidget);
  });
}
