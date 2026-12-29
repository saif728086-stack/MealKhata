import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/dashboard/presentation/bazar_duty_banner.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

/// Item 6: history period picker (চলমান + বন্ধ মাস periods +
/// আগের মাস), each period separately viewable.
/// Item 7: bazar duty confirm from the dashboard banner.
void main() {
  String iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  AccountEntry entry(String id, String member, DateTime date) => AccountEntry(
    id: id,
    table: 'bazar_entries',
    title: 'বাজার',
    amount: 500,
    date: iso(date),
    memberName: member,
  );

  testWidgets('history picker lists periods and filters by picked period', (
    tester,
  ) async {
    final now = DateTime.now();
    final closed = AccountingPeriod(
      id: 'closed-1',
      messId: 'm1',
      startDate: DateTime(now.year, now.month, 1),
      endDate: DateTime(now.year, now.month, 10),
      status: 'closed',
    );
    final open = AccountingPeriod(
      id: 'open-1',
      messId: 'm1',
      startDate: DateTime(now.year, now.month, 11),
      status: 'open',
    );
    final repo = MockAccountsRepository()
      ..periodsValue = [open, closed]
      ..historyValue = [
        entry('open-entry', 'open-member', DateTime(now.year, now.month, 20)),
      ]
      ..historyByPeriodId = {
        'closed-1': [
          entry(
            'closed-entry',
            'closed-member',
            DateTime(now.year, now.month, 5),
          ),
        ],
      };
    final controller = AccountsController(repo);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: HistoryScreen(
          mess: const Mess(id: 'm1', name: 'mess mela'),
          accountsController: controller,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('বাজার — open-member'), findsOneWidget);

    // Open the picker from the AppBar calendar button.
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    expect(find.text('মাস বেছে নিন'), findsOneWidget);
    expect(find.text('চলমান মাস'), findsOneWidget);
    expect(find.text(AccountsController.periodLabel(closed)), findsOneWidget);
    expect(find.text(AccountsController.periodLabel(open)), findsNothing);
    expect(find.text('আগের মাস'), findsWidgets);

    // Pick the বন্ধ মাস sharing this calendar month: only its
    // own entries, queried by period_id.
    await tester.tap(find.text(AccountsController.periodLabel(closed)));
    await tester.pumpAndSettle();
    expect(controller.selectedPeriod?.id, 'closed-1');
    expect(repo.lastHistoryPeriodId, 'closed-1');
    expect(find.text('বাজার — closed-member'), findsOneWidget);
    expect(find.text('বাজার — open-member'), findsNothing);
  });

  group('bazar duty confirm', () {
    BazarDuty duty({String status = BazarDuty.statusPendingDuty}) => BazarDuty(
      id: 'd1',
      userId: 'me',
      date: DateTime.now(),
      name: 'রায়হান',
      status: status,
    );

    testWidgets('assignee banner button sends request, shows অপেক্ষমাণ', (
      tester,
    ) async {
      BazarDuty? asked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BazarDutyBanner(
              duties: [duty()],
              currentUserId: 'me',
              onConfirm: (d, leftover) async {
                asked = d;
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('বাজার হয়েছে'), findsOneWidget);
      expect(find.text('বাকি আছে'), findsOneWidget);

      await tester.tap(find.text('বাজার হয়েছে'));
      await tester.pumpAndSettle();
      expect(find.text('বাজার হয়েছে?'), findsOneWidget);
      await tester.tap(find.text('হ্যাঁ, হয়েছে'));
      await tester.pumpAndSettle();
      expect(asked?.id, 'd1');
      expect(find.text('অপেক্ষমাণ'), findsOneWidget);
      expect(find.text('বাজার হয়েছে'), findsNothing);
    });

    testWidgets('completed duty shows সম্পন্ন and no button', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BazarDutyBanner(
              duties: [duty(status: BazarDuty.statusCompleted)],
              currentUserId: 'me',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('সম্পন্ন'), findsOneWidget);
      expect(find.text('বাজার হয়েছে'), findsNothing);
    });

    test('controller request/decide go through the repository', () async {
      final repo = MockAccountsRepository()..bazarDutyRows = [duty()];
      final controller = AccountsController(repo);
      await controller.loadTodayBazarDuties('m1');

      expect(await controller.requestBazarDutyConfirm('m1', 'd1'), isTrue);
      expect(repo.bazarDutyConfirmRequests, ['d1']);
      expect(
        controller.todayBazarDuties.single.status,
        BazarDuty.statusConfirmRequested,
      );

      expect(
        await controller.decideBazarDutyConfirm('m1', 'd1', approve: true),
        isTrue,
      );
      expect(repo.bazarDutyConfirmDecisions, [('d1', true)]);
    });

    test('status labels', () {
      expect(duty().statusLabel, 'বাকি আছে');
      expect(
        duty(status: BazarDuty.statusConfirmRequested).statusLabel,
        'অপেক্ষমাণ',
      );
      expect(duty(status: BazarDuty.statusCompleted).statusLabel, 'সম্পন্ন');
      expect(duty(status: BazarDuty.statusRejected).statusLabel, 'বাতিল');
      expect(duty(status: BazarDuty.statusRejected).canRequestConfirm, isTrue);
      expect(
        duty(status: BazarDuty.statusCompleted).canRequestConfirm,
        isFalse,
      );
    });
  });
}
