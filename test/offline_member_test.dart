import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/mess/presentation/mess_members_screen.dart';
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

  testWidgets('add member screen matches reference and saves', (tester) async {
    final repository = MockMessRepository();
    final controller = MessController(repository);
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

    expect(find.text('মেস মেম্বার'), findsOneWidget);
    expect(find.text('সকল মেম্বার লিস্ট'), findsOneWidget);
    expect(find.text('নতুন মেম্বার যুক্ত'), findsOneWidget);
    // List tab is default (সদস্য ব্যবস্থাপনা); switch to add.
    await tester.tap(find.text('নতুন মেম্বার যুক্ত'));
    await tester.pumpAndSettle();
    expect(find.text('Md Karim'), findsOneWidget);
    expect(find.text('apu@gmail.com'), findsOneWidget);
    expect(find.text('মেম্বার যুক্ত করুন'), findsOneWidget);

    // Default email auto-generates from the name.
    await tester.enterText(find.byType(TextField).first, 'Karim');
    await tester.pump();
    expect(find.text('karim@miladda.rayhanabedin.tech'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'করিম');
    await tester.pump();
    expect(
      find.textContaining(RegExp(r'member\d{4}@miladda\.rayhanabedin\.tech')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('মেম্বার যুক্ত করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('মেম্বার যুক্ত করুন'));
    await tester.pumpAndSettle();

    // Success switches to the list tab with the ফোন নেই badge.
    expect(find.text('করিম'), findsOneWidget);
    expect(find.text('ফোন নেই'), findsOneWidget);
    expect(controller.members.where((m) => m.isOffline), hasLength(1));
  });

  test('same email cannot be added twice (one email, one mess)', () async {
    final repository = MockMessRepository();
    await repository.addOfflineMember(
      'mock-mess',
      'করিম',
      email: 'karim@gmail.com',
    );
    expect(
      () => repository.addOfflineMember(
        'other-mess',
        'করিম',
        email: 'Karim@gmail.com',
      ),
      throwsA(isA<MessFailure>()),
    );
  });

  test('claim turns offline membership into mine', () async {
    final repository = MockMessRepository();
    await repository.addOfflineMember(
      'mock-mess',
      'করিম',
      email: 'karim@gmail.com',
      role: MessRole.manager,
    );
    repository.currentUserEmail = 'karim@gmail.com';
    await repository.claimOfflineMemberships();
    final claimed = repository.memberList.singleWhere((m) => m.name == 'করিম');
    expect(claimed.isOffline, isFalse);
    expect(claimed.role, MessRole.manager);
  });

  test('claim skipped when already in a mess', () async {
    final repository = MockMessRepository();
    await repository.addOfflineMember(
      'mock-mess',
      'করিম',
      email: 'karim@gmail.com',
    );
    repository.currentUserEmail = 'karim@gmail.com';
    repository.alreadyInMess = true;
    await repository.claimOfflineMemberships();
    final member = repository.memberList.singleWhere((m) => m.name == 'করিম');
    expect(member.isOffline, isTrue);
  });

  testWidgets('real email needs confirmation popup before adding', (
    tester,
  ) async {
    final repository = MockMessRepository();
    final controller = MessController(repository);
    await tester.pumpWidget(
      MaterialApp(
        home: MessMembersScreen(
          mess: const Mess(
            id: 'mock-mess',
            name: 'mess mela',
            myRole: MessRole.manager,
          ),
          controller: controller,
          initialTab: 1,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Rafi');
    await tester.pump();
    expect(find.text('rafi@miladda.rayhanabedin.tech'), findsOneWidget);
    // Manager manually enters a real email.
    await tester.enterText(find.byType(TextField).at(1), 'rafi@gmail.com');
    await tester.pump();
    await tester.ensureVisible(find.text('মেম্বার যুক্ত করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('মেম্বার যুক্ত করুন'));
    await tester.pumpAndSettle();

    // Popup first, nothing added yet.
    expect(find.text('আসল email দিচ্ছেন?'), findsOneWidget);
    expect(controller.members.where((m) => m.isOffline), isEmpty);
    await tester.tap(find.text('বাতিল'));
    await tester.pumpAndSettle();
    expect(controller.members.where((m) => m.isOffline), isEmpty);

    // Confirm adds the member.
    await tester.tap(find.text('মেম্বার যুক্ত করুন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('যোগ করুন'));
    await tester.pumpAndSettle();
    expect(controller.members.where((m) => m.isOffline), hasLength(1));
  });
}
