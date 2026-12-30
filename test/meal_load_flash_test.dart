import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

/// Meal screen spinner flash (Rayhan, 2026-12-30): the live
/// poll reloads members every few seconds; once members are
/// on screen that reload must be silent, never flipping the
/// loading flag that swaps the meal form for a spinner.
void main() {
  test('member reload after first load is silent', () async {
    final controller = MessController(
      MockMessRepository(delay: const Duration(milliseconds: 30)),
    );

    final first = controller.loadMembers('m1');
    expect(controller.isLoadingMembers, isTrue);
    await first;
    expect(controller.isLoadingMembers, isFalse);
    expect(controller.members, isNotEmpty);

    final second = controller.loadMembers('m1');
    // No loading flash while the silent refresh runs.
    expect(controller.isLoadingMembers, isFalse);
    await second;
    expect(controller.isLoadingMembers, isFalse);
    expect(controller.members, isNotEmpty);
  });
}
