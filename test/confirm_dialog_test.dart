import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/my_mess_screen.dart';

void main() {
  testWidgets('delete popup: equal side-by-side buttons, detail box', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await confirmDeleteEntry(
                  context,
                  'মিল — ২.৫০\nতারিখ: 2026-12-27',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('মুছে ফেলবেন?'), findsOneWidget);
    expect(find.textContaining('তারিখ: 2026-12-27'), findsOneWidget);
    expect(find.text('মুছে ফেললে এই হিসাব আর থাকবে না।'), findsOneWidget);

    final cancel = tester.getRect(find.widgetWithText(OutlinedButton, 'বাতিল'));
    final confirm = tester.getRect(
      find.widgetWithText(FilledButton, 'মুছে ফেলুন'),
    );
    // Same row, same height, equal width, cancel left of confirm.
    expect(cancel.top, closeTo(confirm.top, 1));
    expect(cancel.height, closeTo(confirm.height, 1));
    expect(cancel.width, closeTo(confirm.width, 1));
    expect(cancel.right, lessThan(confirm.left));

    await tester.tap(find.text('বাতিল'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('my mess shows waiting state while join request pending', (
    tester,
  ) async {
    final repository = MockMessRepository();
    await repository.joinMess(code: 'SP5LRG');
    final controller = MessController(repository);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MyMessScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('যোগ দেওয়ার অনুরোধ করেছেন'), findsOneWidget);
    expect(find.text('ম্যানেজারের অনুমোদনের অপেক্ষায়'), findsOneWidget);
    expect(find.text('অনুরোধ বাতিল করুন'), findsOneWidget);
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsNothing);
  });
}
