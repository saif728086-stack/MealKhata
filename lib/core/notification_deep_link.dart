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
