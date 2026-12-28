import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/mess_members_screen.dart';

void main() {
  group('special permission (can_add)', () {
    test('manager and permitted member can add, plain member cannot', () {
      const manager = Mess(id: 'm', name: 'মেস', myRole: MessRole.manager);
      const permitted = Mess(
        id: 'm',
        name: 'মেস',
        myRole: MessRole.member,
        myCanAdd: true,
      );
      const plain = Mess(id: 'm', name: 'মেস', myRole: MessRole.member);
      expect(manager.canAddEntries, isTrue);
      expect(permitted.canAddEntries, isTrue);
      expect(plain.canAddEntries, isFalse);
    });

    test('manager grants and revokes permission', () async {
      final repo = MockMessRepository();
      final controller = MessController(repo);
      expect(
        await controller.setMemberCanAdd('mock-mess', 'user-1', true),
        isTrue,
      );
      expect(repo.canAddByUser['user-1'], isTrue);
      expect(
        await controller.setMemberCanAdd('mock-mess', 'user-1', false),
        isTrue,
      );
      expect(repo.canAddByUser['user-1'], isFalse);
    });

    testWidgets('chip tap asks confirmation before granting', (tester) async {
      final repo = MockMessRepository();
      repo.memberList.add(
        const MessMember(id: 'user-1', name: 'রাকিব', role: MessRole.member),
      );
      final controller = MessController(repo);
      await tester.pumpWidget(
        MaterialApp(
          home: MessMembersScreen(
            mess: const Mess(
              id: 'mock-mess',
              name: 'mess mela',
              myRole: MessRole.manager,
            ),
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No plain switch; chip shows locked state.
      expect(find.byType(Switch), findsNothing);
      expect(find.text('শুধু হিসাব দেখতে পারে — অনুমতি দিন'), findsOneWidget);

      // One tap only opens the confirmation, grants nothing.
      await tester.ensureVisible(
        find.text('শুধু হিসাব দেখতে পারে — অনুমতি দিন'),
      );
      await tester.tap(find.text('শুধু হিসাব দেখতে পারে — অনুমতি দিন'));
      await tester.pumpAndSettle();
      expect(find.text('অনুমতি দিতে চান?'), findsOneWidget);
      expect(
        find.textContaining('মিল, বাজার, টাকা জমা আর অন্যান্য খরচ'),
        findsOneWidget,
      );
      expect(repo.canAddByUser['user-1'], isNull);

      // Cancel keeps it off.
      await tester.tap(find.text('বাতিল'));
      await tester.pumpAndSettle();
      expect(repo.canAddByUser['user-1'], isNull);

      // Confirm grants.
      await tester.tap(find.text('শুধু হিসাব দেখতে পারে — অনুমতি দিন'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('অনুমতি দিন'));
      await tester.pumpAndSettle();
      expect(repo.canAddByUser['user-1'], isTrue);
    });
  });

  group('meal request', () {
    test('member sends request, manager approves', () async {
      final repo = MockMessRepository();
      final controller = MessController(repo);
      final date = DateTime(2026, 12, 29);
      expect(
        await controller.createMealRequest(
          messId: 'mock-mess',
          date: date,
          mealOn: false,
          note: 'বাড়ি যাবো',
        ),
        isTrue,
      );
      final mine = await controller.myMealRequests('mock-mess');
      expect(mine, hasLength(1));
      expect(mine.first.mealOn, isFalse);
      expect(mine.first.isPending, isTrue);

      await controller.loadPendingMealRequests('mock-mess');
      expect(controller.pendingMealRequests, hasLength(1));
      expect(
        await controller.decideMealRequest('mock-mess', mine.first.id, true),
        isTrue,
      );
      expect(controller.pendingMealRequests, isEmpty);
      final after = await controller.myMealRequests('mock-mess');
      expect(after.first.status, 'approved');
    });

    test('re-sending same date and type replaces pending request', () async {
      final repo = MockMessRepository();
      final controller = MessController(repo);
      final date = DateTime(2026, 12, 30);
      await controller.createMealRequest(
        messId: 'mock-mess',
        date: date,
        mealOn: true,
        quantity: 1,
      );
      await controller.createMealRequest(
        messId: 'mock-mess',
        date: date,
        mealOn: true,
        quantity: 2,
      );
      final mine = await controller.myMealRequests('mock-mess');
      expect(mine, hasLength(1));
      expect(mine.first.quantity, 2);
    });
  });

  group('profile picture', () {
    test('upload stores avatar url on current user', () async {
      final repo = MockAuthRepository();
      final controller = AuthController(repo);
      await controller.signIn(email: 'a@b.com', password: 'password123');
      final ok = await controller.uploadAvatar(
        Uint8List.fromList([1, 2, 3]),
        'jpg',
      );
      expect(ok, isTrue);
      expect(repo.avatarUploads, 1);
      expect(controller.currentUser?.avatarUrl, 'mock://avatar.jpg');
    });
  });
}
