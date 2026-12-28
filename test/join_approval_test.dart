import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/mess_members_screen.dart';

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

  testWidgets(
    'pending card at phone width: name horizontal, both buttons work',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repository = MockMessRepository();
      repository.pendingList.addAll(const [
        MessMember(id: 'u1', name: 'saif hasan', role: MessRole.member),
        MessMember(id: 'u2', name: 'রাকিব', role: MessRole.member),
      ]);
      final controller = MessController(repository);
      const mess = Mess(
        id: 'mock-mess',
        name: 'mess mela',
        myRole: MessRole.manager,
        code: 'SP5LRG',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: MessMembersBody(
                mess: mess,
                controller: controller,
                showInvite: false,
                showTabs: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Name reads horizontally, not letter-by-letter vertically.
      final nameSize = tester.getSize(find.text('saif hasan'));
      expect(nameSize.width, greaterThan(nameSize.height * 3));
      expect(find.text('মেসে যোগ দিতে চায়'), findsNWidgets(2));
      expect(find.text('অনুমোদন করুন'), findsNWidgets(2));
      expect(find.text('বাতিল করুন'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // Approve asks for confirmation first, then removes it.
      await tester.tap(find.text('অনুমোদন করুন').first);
      await tester.pumpAndSettle();
      expect(find.text('অনুমোদন করবেন?'), findsOneWidget);
      await tester.tap(find.text('অনুমোদন করুন').last);
      await tester.pumpAndSettle();
      expect(find.text('saif hasan'), findsNothing);
      expect(controller.pendingMembers.length, 1);

      // Reject also confirms first, then removes the request.
      await tester.tap(find.text('বাতিল করুন').first);
      await tester.pumpAndSettle();
      expect(find.text('অনুরোধ বাতিল করবেন?'), findsOneWidget);
      await tester.tap(find.text('বাতিল করুন').last);
      await tester.pumpAndSettle();
      expect(controller.pendingMembers, isEmpty);
      expect(find.text('অনুমোদন করুন'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
