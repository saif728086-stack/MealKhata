import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/notification_deep_link.dart';

void main() {
  test('notification kind lands on its own place', () {
    expect(notificationRouteForKind('notice'), '/notice');
    expect(notificationRouteForKind('bazar_duty'), '/duty');
    expect(notificationRouteForKind('chat_message'), '/chat');
    expect(notificationRouteForKind('meal_request'), '/meal-request');
    expect(notificationRouteForKind('meal_request_decided'), '/meal-request');
    expect(notificationRouteForKind('join_request'), '/mess-members');
    expect(notificationRouteForKind('permission'), '/mess-members');
    expect(notificationRouteForKind('meal'), '/history');
    expect(notificationRouteForKind('deposit'), '/history');
    expect(notificationRouteForKind('bazar'), '/history');
    expect(notificationRouteForKind('expense'), '/history');
    expect(notificationRouteForKind('month_closed'), '/report');
    expect(notificationRouteForKind('join_approved'), '/dashboard');
    expect(notificationRouteForKind('unknown'), '/dashboard');
  });

  /// Push tap stack (Rayhan, 2026-12-31): duty opened from a
  /// notification, back landed on the spent splash and the
  /// app stuck there. The dashboard must sit underneath
  /// every deep-linked screen, cold and warm start alike.
  group('openNotificationDestination', () {
    final navigatorKey = GlobalKey<NavigatorState>();

    Future<void> pumpApp(WidgetTester tester, String initialRoute) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          initialRoute: initialRoute,
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => Scaffold(body: Text('screen:${settings.name}')),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('cold start: duty over dashboard, back goes home', (
      tester,
    ) async {
      await pumpApp(tester, '/splash');
      expect(find.text('screen:/splash'), findsOneWidget);

      openNotificationDestination(navigatorKey.currentState!, '/duty');
      await tester.pumpAndSettle();
      expect(find.text('screen:/duty'), findsOneWidget);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('screen:/dashboard'), findsOneWidget);
      expect(find.text('screen:/splash'), findsNothing);
    });

    testWidgets('warm start: duty over dashboard, back goes home', (
      tester,
    ) async {
      await pumpApp(tester, '/dashboard');
      navigatorKey.currentState!.pushNamed('/chat');
      await tester.pumpAndSettle();
      expect(find.text('screen:/chat'), findsOneWidget);

      openNotificationDestination(navigatorKey.currentState!, '/duty');
      await tester.pumpAndSettle();
      expect(find.text('screen:/duty'), findsOneWidget);

      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('screen:/dashboard'), findsOneWidget);
    });

    testWidgets('dashboard destination lands on dashboard alone', (
      tester,
    ) async {
      await pumpApp(tester, '/splash');
      openNotificationDestination(navigatorKey.currentState!, '/dashboard');
      await tester.pumpAndSettle();
      expect(find.text('screen:/dashboard'), findsOneWidget);
      expect(navigatorKey.currentState!.canPop(), isFalse);
    });
  });
}
