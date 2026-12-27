import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  group('Join approval', () {
    test('join creates pending request, not active membership', () async {
      final repository = MockMessRepository();
      final controller = MessController(repository);
      final ok = await controller.joinMess(code: 'AB12CD');
      expect(ok, isTrue);
      expect(controller.resultMess?.isPending, isTrue);
      expect(controller.myMesses, isEmpty);
      expect(controller.pendingRequest?.name, 'নমুনা মেস');
    });

    test('cancel clears pending request', () async {
      final repository = MockMessRepository();
      final controller = MessController(repository);
      await controller.joinMess(code: 'AB12CD');
      expect(await controller.cancelJoinRequest(), isTrue);
      expect(controller.pendingRequest, isNull);
    });

    test('manager approve/reject removes from pending list', () async {
      final repository = MockMessRepository();
      repository.pendingList.addAll(const [
        MessMember(id: 'u1', name: 'রাকিব', role: MessRole.member),
        MessMember(id: 'u2', name: 'সাকিব', role: MessRole.member),
      ]);
      final controller = MessController(repository);
      await controller.loadPendingMembers('mock-mess');
      expect(controller.pendingMembers.length, 2);
      expect(await controller.approveMember('mock-mess', 'u1'), isTrue);
      expect(controller.pendingMembers.length, 1);
      expect(await controller.rejectMember('mock-mess', 'u2'), isTrue);
      expect(controller.pendingMembers, isEmpty);
    });
  });
}
