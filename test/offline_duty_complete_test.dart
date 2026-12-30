import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';

/// Phone-less member's duty (Rayhan, 2026-12-31): the
/// manager completes it directly with the leftover flow;
/// the net amount becomes a bazar entry exactly once.
/// Live completion needs migration 00034 (guard allows
/// manager pending -> completed for offline assignees).
void main() {
  test('manager completes offline duty, net entry added once', () async {
    final repo = MockAccountsRepository()
      ..bazarDutyRows = [
        BazarDuty(
          id: 'd1',
          userId: 'offline-1',
          date: DateTime(2026, 12, 31),
          name: 'করিম',
          bazarAmount: 1000,
        ),
      ];

    await repo.completeOfflineBazarDuty('d1', leftoverAmount: 150);
    expect(repo.bazarDutyRows.single.status, BazarDuty.statusCompleted);
    expect(repo.bazarDutyRows.single.leftoverAmount, 150);
    expect(repo.bazarDutyEntriesAdded, [('d1', 'offline-1', 850.0)]);

    // Second call (double tap / retry) adds nothing again.
    await repo.completeOfflineBazarDuty('d1', leftoverAmount: 150);
    expect(repo.bazarDutyEntriesAdded, hasLength(1));
  });

  test('offline duty without amount completes with no entry', () async {
    final repo = MockAccountsRepository()
      ..bazarDutyRows = [
        BazarDuty(
          id: 'd2',
          userId: 'offline-1',
          date: DateTime(2026, 12, 31),
          name: 'করিম',
        ),
      ];
    await repo.completeOfflineBazarDuty('d2');
    expect(repo.bazarDutyRows.single.status, BazarDuty.statusCompleted);
    expect(repo.bazarDutyEntriesAdded, isEmpty);
  });
}
