import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/retry.dart';
import 'package:mealkhata/core/widgets/error_state.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'slow first attempt gets longer last attempt, no false offline',
    () async {
      var calls = 0;
      final result = await withRetry(
        () async {
          calls++;
          // Cold connection: first try hangs past 700ms, the
          // retry answers within the longer budget.
          await Future<void>.delayed(
            Duration(milliseconds: calls == 1 ? 900 : 300),
          );
          return 'ok';
        },
        maxAttempts: 2,
        baseDelay: const Duration(milliseconds: 10),
        attemptTimeout: const Duration(milliseconds: 100),
        lastAttemptTimeout: const Duration(seconds: 2),
      );
      expect(result, 'ok');
      expect(calls, 2);
    },
  );

  testWidgets('offline buttons stacked, full labels visible', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: ErrorState(
              title: 'ইন্টারনেট সংযোগ নেই',
              message: 'ইন্টারনেট সংযোগ নেই। নেট চালু করে আবার চেষ্টা করুন।',
              onRetry: () {},
              secondaryLabel: 'সর্বশেষ ডিটেইলস',
              onSecondary: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final retry = find.text('আবার চেষ্টা করুন');
    final last = find.text('সর্বশেষ ডিটেইলস');
    expect(retry, findsOneWidget);
    expect(last, findsOneWidget);
    // Stacked: retry fully above last-details, no ellipsis cut.
    expect(
      tester.getBottomLeft(retry).dy,
      lessThan(tester.getTopLeft(last).dy),
    );
    final retryText = tester.widget<Text>(retry);
    expect(retryText.overflow, isNot(TextOverflow.ellipsis));
  });

  test('permission toggle reload keeps member order stable', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = MockMessRepository()
      ..memberList.clear()
      ..memberList.addAll(const [
        MessMember(id: 'a', name: 'rafi', role: MessRole.manager),
        MessMember(id: 'b', name: 'rakib', role: MessRole.member),
        MessMember(id: 'c', name: 'soikot', role: MessRole.member),
      ]);
    final controller = MessController(repo);
    await controller.loadMembers('m1');
    expect([for (final m in controller.members) m.id], ['a', 'b', 'c']);
    // Server returns the updated row last after can_add toggle.
    repo.memberList
      ..clear()
      ..addAll(const [
        MessMember(id: 'a', name: 'rafi', role: MessRole.manager),
        MessMember(id: 'c', name: 'soikot', role: MessRole.member),
        MessMember(id: 'b', name: 'rakib', role: MessRole.member, canAdd: true),
      ]);
    await controller.loadMembers('m1');
    expect([for (final m in controller.members) m.id], ['a', 'b', 'c']);
    expect(controller.members[1].canAdd, isTrue);
  });
}
