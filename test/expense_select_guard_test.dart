import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('অন্যান্য খরচে কাউকে সিলেক্ট না করলে submit হয় না', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockAccountsRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AddEntryScreen(
          kind: EntryKind.expense,
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(repo),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Amount first, then deselect the only (auto-selected)
    // member: 0৳ per person must NOT submit to everyone.
    await tester.enterText(find.widgetWithText(TextField, 'যেমন: 500'), '1100');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('নমুনা সদস্য'));
    await tester.tap(find.text('নমুনা সদস্য'));
    await tester.pumpAndSettle();

    expect(find.text('কমপক্ষে একজন সদস্য সিলেক্ট করুন'), findsWidgets);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'খরচ যুক্ত করুন'),
    );
    // Tappable: tap shows the reason, saves nothing.
    expect(button.onPressed, isNotNull);
    await tester.ensureVisible(find.text('খরচ যুক্ত করুন'));
    await tester.tap(find.text('খরচ যুক্ত করুন'));
    await tester.pumpAndSettle();
    expect(repo.addCalls, 0);
    expect(find.text('হিসাব যোগ হয়েছে'), findsNothing);
  });

  test('repository rejects empty share list', () async {
    final repo = MockAccountsRepository();
    await expectLater(
      repo.addExpense(
        messId: 'm1',
        amount: 1100,
        category: 'অন্যান্য',
        shareUserIds: const [],
        date: DateTime(2026, 12, 30),
      ),
      throwsA(
        isA<AccountsFailure>().having(
          (f) => f.message,
          'message',
          'কমপক্ষে একজন সদস্য সিলেক্ট করুন',
        ),
      ),
    );
    expect(repo.addCalls, 0);
  });

  testWidgets('history card shows everyone share names', (tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final repo = MockAccountsRepository()
      ..historyValue = [
        AccountEntry(
          id: 'e1',
          table: 'expenses',
          title: 'অন্যান্য খরচ',
          amount: 1100,
          date:
              '${now.year}-${now.month.toString().padLeft(2, '0')}-'
              '${now.day.toString().padLeft(2, '0')}',
          memberName: 'rafi',
          shareNames: const [
            'rafi',
            'saif hasan',
            'rakib',
            'sakib',
            'rayhan',
            'soikot',
          ],
        ),
      ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('অন্যান্য খরচ — rafi'), findsNothing);
    expect(
      find.textContaining('6 জনে ভাগ • মাথাপিছু 183.33 ৳ • rafi, saif hasan'),
      findsOneWidget,
    );
  });

  testWidgets('history single expense shows subject, not creator', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    AccountEntry single(String id, String subject) => AccountEntry(
      id: id,
      table: 'expenses',
      title: 'অন্যান্য খরচ',
      amount: 1100,
      date: date,
      memberName: 'rafi',
      shareNames: [subject],
    );
    final repo = MockAccountsRepository()
      ..historyValue = [single('e1', 'rafi'), single('e2', 'saif hasan')];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(
            id: 'm1',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('অন্যান্য খরচ — rafi'), findsOneWidget);
    expect(find.text('অন্যান্য খরচ — saif hasan'), findsOneWidget);
  });

  test('bazar-duty marker hidden from display note', () {
    final entry = BazarEntry(
      id: 'b1',
      buyerId: 'u1',
      buyerName: 'rafi',
      amount: 3000,
      date: DateTime(2026, 12, 30),
      note:
          'বাজার ডিউটি থেকে যোগ হয়েছে '
          '[bazar-duty:123e4567-e89b-12d3-a456-426614174000]',
    );
    expect(entry.note, 'বাজার ডিউটি থেকে যোগ হয়েছে');
    expect(cleanEntryNote('[bazar-duty:abc]'), isNull);
    expect(cleanEntryNote('চাল, তেল'), 'চাল, তেল');
  });
}
