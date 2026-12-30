import 'package:flutter_test/flutter_test.dart';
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
}
