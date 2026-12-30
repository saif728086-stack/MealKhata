import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/mess_members_screen.dart';

class _FailingCanAddRepository extends MockMessRepository {
  @override
  Future<void> setMemberCanAdd(String messId, String userId, bool canAdd) =>
      throw const MessFailure('শুধু ম্যানেজার এই কাজটি করতে পারবেন।');
}

/// হিসাব যোগের অনুমতি (Rayhan, 2026-12-31): the member
/// card shows who holds the permission; only the manager
/// sees the toggle to change it; a failed toggle shows the
/// real reason, not a generic 'কাজটি হয়নি'.
void main() {
  MockMessRepository repoWithPermittedMember() {
    final repo = MockMessRepository();
    repo.memberList.add(
      const MessMember(
        id: 'user-1',
        name: 'রাকিব',
        role: MessRole.member,
        canAdd: true,
      ),
    );
    repo.memberList.add(
      const MessMember(id: 'user-2', name: 'সাকিব', role: MessRole.member),
    );
    return repo;
  }

  Future<void> pumpMembers(
    WidgetTester tester,
    MockMessRepository repo, {
    required MessRole myRole,
  }) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MessMembersScreen(
          mess: Mess(id: 'mock-mess', name: 'mess mela', myRole: myRole),
          controller: MessController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('permitted member card carries the badge for everyone', (
    tester,
  ) async {
    await pumpMembers(
      tester,
      repoWithPermittedMember(),
      myRole: MessRole.member,
    );
    expect(find.text('হিসাব যোগের অনুমতি আছে'), findsOneWidget);
    // A normal member (even a permitted one) gets no toggle
    // to change anyone's permission.
    expect(find.text('হিসাব যোগ করার অনুমতি'), findsNothing);
    expect(
      find.byKey(const Key('permission-neon-toggle-user-1')),
      findsNothing,
    );
  });

  testWidgets('manager sees badge and the toggle on the card', (tester) async {
    await pumpMembers(
      tester,
      repoWithPermittedMember(),
      myRole: MessRole.manager,
    );
    expect(find.text('হিসাব যোগের অনুমতি আছে'), findsOneWidget);
    expect(
      find.byKey(const Key('permission-neon-toggle-user-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('permission-neon-toggle-user-2')),
      findsOneWidget,
    );
  });

  testWidgets('failed toggle shows the real reason', (tester) async {
    final repo = _FailingCanAddRepository();
    repo.memberList.add(
      const MessMember(id: 'user-1', name: 'রাকিব', role: MessRole.member),
    );
    await pumpMembers(tester, repo, myRole: MessRole.manager);

    await tester.ensureVisible(find.text('হিসাব যোগ করার অনুমতি'));
    await tester.tap(find.text('হিসাব যোগ করার অনুমতি'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('অনুমতি দিন'));
    await tester.pumpAndSettle();

    expect(find.text('শুধু ম্যানেজার এই কাজটি করতে পারবেন।'), findsOneWidget);
    expect(find.text('কাজটি হয়নি'), findsNothing);
  });
}
