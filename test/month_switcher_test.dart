import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';

void main() {
  test('month switcher: past month queries, future blocked', () async {
    final repo = MockAccountsRepository();
    final controller = AccountsController(repo);
    final now = DateTime.now();

    expect(controller.isCurrentMonth, isTrue);
    expect(controller.selectedMonth, DateTime(now.year, now.month));

    // Cannot go into the future.
    expect(controller.changeMonth(1), isFalse);
    expect(controller.isCurrentMonth, isTrue);

    // Step back one month; all queries follow the selected month.
    expect(controller.changeMonth(-1), isTrue);
    expect(controller.isCurrentMonth, isFalse);
    final prev = DateTime(now.year, now.month - 1);
    expect(controller.selectedMonth, prev);

    await controller.loadSummary('m1');
    await controller.detailedMonth('m1');
    await controller.memberBalances('m1');
    expect(repo.lastSummaryMonth, prev);
    expect(repo.lastDetailedMonth, prev);
    expect(repo.lastBalancesMonth, prev);

    // Back to current month.
    expect(controller.changeMonth(1), isTrue);
    expect(controller.isCurrentMonth, isTrue);
    expect(controller.changeMonth(1), isFalse);
  });
}
