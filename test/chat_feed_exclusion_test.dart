import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

/// Chat in the notification feed (Rayhan, 2026-12-31):
/// chat_message rows never show in the নোটিফিকেশন list —
/// chat has its own screen/badge and the push still comes.
/// Other kinds show as before; a feed of only chat rows
/// reads as empty.
void main() {
  MessNotification row(String id, String kind, String title, String body) =>
      MessNotification(
        id: id,
        kind: kind,
        title: title,
        body: body,
        createdAt: DateTime(2026, 12, 31, 10),
      );

  Future<void> pumpFeed(
    WidgetTester tester,
    List<MessNotification> rows,
  ) async {
    final repo = MockAccountsRepository()..notificationRows = rows;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: NotificationsScreen(
          mess: const Mess(id: 'm1', name: 'Future engineer'),
          accountsController: AccountsController(repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('chat_message rows are hidden, others show', (tester) async {
    await pumpFeed(tester, [
      row('c1', 'chat_message', 'মেস চ্যাট', 'আসসালামু আলাইকুম'),
      row('m1', 'meal', 'মিল যোগ হয়েছে', 'rafi-এর মিল যোগ হয়েছে।'),
    ]);
    expect(find.text('আসসালামু আলাইকুম'), findsNothing);
    expect(find.text('মেস চ্যাট'), findsNothing);
    expect(find.textContaining('মিল'), findsWidgets);
  });

  testWidgets('feed of only chat rows reads as empty', (tester) async {
    await pumpFeed(tester, [row('c1', 'chat_message', 'মেস চ্যাট', 'হ্যালো')]);
    expect(find.text('হ্যালো'), findsNothing);
    expect(find.textContaining('এখনো কোনো নোটিফিকেশন নেই'), findsOneWidget);
  });
}
