import 'package:material_ui/material_ui.dart';

/// Where a notification tap lands (Rayhan, 2026-12-30):
/// the place the notification is about, not just the app.
/// Used by both the in-app feed and push taps.
String notificationRouteForKind(String kind) => switch (kind) {
  'notice' => '/notice',
  'bazar_duty' => '/duty',
  'chat_message' => '/chat',
  'meal_request' || 'meal_request_decided' => '/meal-request',
  'join_request' || 'permission' => '/mess-members',
  'meal' || 'deposit' || 'bazar' || 'expense' => '/history',
  'month_closed' || 'month_started' => '/report',
  _ => '/dashboard',
};

/// Open a push-notification destination with the dashboard
/// underneath it, cold start and warm start alike.
///
/// Cold start used to push the target (e.g. /duty) straight
/// onto the splash route: back from duty landed on the
/// splash, whose one-shot timer had already been spent, so
/// the app sat stuck on the splash screen (Rayhan,
/// 2026-12-31). Resetting to the dashboard first also
/// disposes the splash (cancelling its timer) and gives
/// every deep-linked screen a home to go back to.
void openNotificationDestination(
  NavigatorState navigator,
  String route, {
  Object? arguments,
}) {
  navigator.pushNamedAndRemoveUntil('/dashboard', (_) => false);
  if (route != '/dashboard') {
    navigator.pushNamed(route, arguments: arguments);
  }
}
