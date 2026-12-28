import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/widgets/widgets.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  testWidgets('dashboard and list skeletons render shimmer blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [DashboardSkeleton(), ListSkeleton(count: 2)],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('mess controller starts not-loaded so empty state cannot flash', () {
    final controller = MessController(MockMessRepository());
    expect(controller.hasLoadedMesses, isFalse);
    expect(controller.hasLoadedMembers, isFalse);
  });
}
