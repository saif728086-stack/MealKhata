import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/dashboard/presentation/bazar_duty_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bazar duty amount (টাকা নিয়ে যাবে): assign saves the amount,
/// manager approval adds it once as a bazar entry for the
/// assignee, and the completed banner swipes away for good.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  BazarDuty duty({
    String id = 'd1',
    String userId = 'me',
    String status = BazarDuty.statusPendingDuty,
    double? amount,
  }) => BazarDuty(
    id: id,
    userId: userId,
    date: DateTime(2026, 12, 29),
    name: 'রায়হান',
    status: status,
    bazarAmount: amount,
  );

  group('amount input parsing', () {
    test('empty means no amount, still valid', () {
      expect(BazarDuty.parseAmountInput(''), (null, true));
      expect(BazarDuty.parseAmountInput('  '), (null, true));
    });

    test('plain, decimal, comma and Bangla digits parse', () {
      expect(BazarDuty.parseAmountInput('500'), (500.0, true));
      expect(BazarDuty.parseAmountInput('1,250.50'), (1250.5, true));
      expect(BazarDuty.parseAmountInput('৫০০'), (500.0, true));
    });

    test('zero, negative and junk are invalid', () {
      expect(BazarDuty.parseAmountInput('0').$2, isFalse);
      expect(BazarDuty.parseAmountInput('-5').$2, isFalse);
      expect(BazarDuty.parseAmountInput('abc').$2, isFalse);
      expect(BazarDuty.parseAmountInput('5.5.5').$2, isFalse);
    });

    test('entry note carries the once-only marker', () {
      expect(duty().entryNote, 'বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:d1]');
      expect(duty(amount: 500).hasAmount, isTrue);
      expect(duty(amount: 0).hasAmount, isFalse);
      expect(duty().hasAmount, isFalse);
    });
  });

  group('assign + approve through the repository', () {
    test('assign saves amount; approve adds entry once only', () async {
      final repo = MockAccountsRepository();
      await repo.assignBazarDuty(
        messId: 'm1',
        userId: 'u2',
        date: DateTime(2026, 12, 29),
        amount: 500,
      );
      expect(repo.bazarDutyAssignments, [('m1', 'u2', 500.0)]);
      final assigned = repo.bazarDutyRows.single;
      expect(assigned.bazarAmount, 500);

      // Assignee asks, manager approves: one entry for u2.
      await repo.requestBazarDutyConfirm(assigned.id);
      await repo.decideBazarDutyConfirm(assigned.id, approve: true);
      expect(repo.bazarDutyEntriesAdded, [(assigned.id, 'u2', 500.0)]);
      expect(repo.bazarDutyRows.single.isCompleted, isTrue);

      // Double approve / retry must not add a second entry.
      await repo.decideBazarDutyConfirm(assigned.id, approve: true);
      expect(repo.bazarDutyEntriesAdded, hasLength(1));
    });

    test('no amount or rejection adds no entry', () async {
      final repo = MockAccountsRepository()
        ..bazarDutyRows = [
          duty(id: 'd-no-amount', status: BazarDuty.statusConfirmRequested),
          duty(
            id: 'd-rejected',
            status: BazarDuty.statusConfirmRequested,
            amount: 300,
          ),
        ];
      await repo.decideBazarDutyConfirm('d-no-amount', approve: true);
      await repo.decideBazarDutyConfirm('d-rejected', approve: false);
      expect(repo.bazarDutyEntriesAdded, isEmpty);
    });
  });

  group('banner amount + completed swipe', () {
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

    testWidgets('assignee card shows টাকা নিয়ে যাবে amount', (tester) async {
      await pump(tester, [duty(amount: 500)], 'me');
      expect(find.text('টাকা নিয়ে যাবে: 500 টাকা'), findsOneWidget);
      // Pending duty must not swipe away.
      expect(find.byType(Dismissible), findsNothing);
    });

    testWidgets('others line shows the amount', (tester) async {
      await pump(tester, [duty(userId: 'u2', amount: 750)], 'me');
      expect(find.text('আজ বাজার: রায়হান • 750 টাকা'), findsOneWidget);
    });

    testWidgets('completed card swipes away and stays gone', (tester) async {
      final completed = duty(status: BazarDuty.statusCompleted, amount: 500);
      await pump(tester, [completed], 'me');
      expect(find.text('আজকের বাজার সম্পন্ন'), findsOneWidget);
      expect(find.text('বাজার খরচে যোগ হয়েছে: 500 টাকা'), findsOneWidget);
      expect(find.byType(Dismissible), findsOneWidget);

      await tester.drag(find.byType(Dismissible), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('আজকের বাজার সম্পন্ন'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList('dismissed_completed_bazar_duties'),
        contains('d1'),
      );

      // Fresh banner (app reopen): still hidden from storage.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await pump(tester, [completed], 'me');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('আজকের বাজার সম্পন্ন'), findsNothing);
    });

    testWidgets('completed others line swipes away to the right', (
      tester,
    ) async {
      await pump(tester, [
        duty(userId: 'u2', status: BazarDuty.statusCompleted),
      ], 'me');
      expect(find.text('আজ বাজার: রায়হান'), findsOneWidget);
      expect(find.byType(Dismissible), findsOneWidget);

      await tester.drag(find.byType(Dismissible), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('আজ বাজার: রায়হান'), findsNothing);
    });

    testWidgets('dismissed own duty still shows others pending line', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'dismissed_completed_bazar_duties': ['d1'],
      });
      await pump(tester, [
        duty(status: BazarDuty.statusCompleted, amount: 500),
        duty(id: 'd2', userId: 'u2'),
      ], 'me');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('আজকের বাজার সম্পন্ন'), findsNothing);
      expect(find.text('আজ বাজার: রায়হান'), findsOneWidget);
    });
  });
}
