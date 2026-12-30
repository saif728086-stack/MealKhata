import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/unread_counts.dart';
import 'package:mealkhata/core/widgets/count_badge.dart';

/// Chat unread badge (Rayhan, 2026-12-31): small round
/// circle, never a long pill; 9+ stays compact. Own chat
/// messages never count (actor excluded in the dashboard
/// count; the DB trigger migration 00033 keeps the sender
/// from getting a row at all).
void main() {
  test('badge label caps chat at 9+', () {
    expect(UnreadCounts.badgeLabel(3, capAtNine: true), '3');
    expect(UnreadCounts.badgeLabel(9, capAtNine: true), '9');
    expect(UnreadCounts.badgeLabel(10, capAtNine: true), '9+');
    expect(UnreadCounts.badgeLabel(250, capAtNine: true), '9+');
    expect(UnreadCounts.badgeLabel(25), '25');
    expect(UnreadCounts.badgeLabel(250), '99+');
  });

  testWidgets('badge is a fixed round circle at any count', (tester) async {
    for (final count in [1, 9, 10, 99]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: CountBadge(count: count, capAtNine: true)),
          ),
        ),
      );
      final size = tester.getSize(find.byType(CountBadge));
      expect(size.width, size.height, reason: 'count $count stays round');
      expect(size.width, 20, reason: 'count $count stays compact');
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(CountBadge),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.shape, BoxShape.circle);
    }
    expect(find.text('9+'), findsOneWidget);
  });

  testWidgets('zero count hides the badge', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: CountBadge(count: 0))),
      ),
    );
    expect(find.byType(Container), findsNothing);
  });
}
