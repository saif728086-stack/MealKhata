import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  test('offline member added by name appears in member list', () async {
    final repository = MockMessRepository();
    final controller = MessController(repository);

    final ok = await controller.addOfflineMember('mock-mess', 'করিম');

    expect(ok, isTrue);
    final offline = controller.members.where((m) => m.isOffline).toList();
    expect(offline, hasLength(1));
    expect(offline.single.name, 'করিম');
    expect(offline.single.role, MessRole.member);
    expect(offline.single.id, isNotEmpty);
  });

  test('offline member with empty name is rejected', () async {
    final repository = MockMessRepository();
    expect(
      () => repository.addOfflineMember('mock-mess', '  '),
      throwsA(isA<MessFailure>()),
    );
  });
}
