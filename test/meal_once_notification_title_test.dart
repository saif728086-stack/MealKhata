import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/domain/notification_display.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/accounts/presentation/add_entry_screen.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

void main() {
  test('notification titles carry emoji like Mess Manager', () {
    expect(notificationTitleForKind('meal'), '🍔🍛 মিল যুক্ত করা হয়েছে');
    expect(notificationTitleForKind('deposit'), '💰 টাকা জমা করা হয়েছে');
    expect(notificationTitleForKind('bazar'), '🛒 বাজার খরচ যুক্ত করা হয়েছে');
    expect(
      notificationTitleForKind('expense'),
      '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে',
    );
    for (final kind in knownNotificationKinds) {
      expect(
        notificationTitleForKind(kind).runes.first,
        greaterThan(0x2000),
        reason: kind,
      );
      expect(notificationEmojiForKind(kind), isNotEmpty, reason: kind);
    }
    expect(
      emojiNotificationTitle('month_closed', 'মাস বন্ধ হয়েছে'),
      '📋 মাস বন্ধ হয়েছে',
    );
    expect(emojiNotificationTitle('chat_message', 'মেস চ্যাট'), '💬 মেস চ্যাট');
    expect(
      emojiNotificationTitle('meal_request_decided', 'মিল রিকুয়েস্ট বাতিল'),
      '❌ মিল রিকুয়েস্ট বাতিল',
    );
  });

  testWidgets('meal screen: tabs, scope, already-added lock', (tester) async {
    const mess = Mess(
      id: 'm1',
      name: 'mess mela',
      code: 'SP5LRG',
      myRole: MessRole.manager,
    );
    // Mock member id is '' and already has today's meal.
    final accounts = MockAccountsRepository()..mealUserIdsValue = {''};
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AddEntryScreen(
          kind: EntryKind.meal,
          mess: mess,
          accountsController: AccountsController(accounts),
          messController: MessController(MockMessRepository()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('মিল রিকুয়েস্ট'), findsOneWidget);
    expect(find.text('মেম্বার সংখ্যা সিলেক্ট করুন'), findsOneWidget);
    expect(find.text('সকল মেম্বারের মিল যুক্ত'), findsOneWidget);
    expect(find.text('মিলের তারিখ সিলেক্ট করুন'), findsOneWidget);
    expect(find.text('মেম্বারদের মিল সংখ্যা সেট করুন'), findsOneWidget);
    expect(find.text('সকাল'), findsOneWidget);
    expect(find.text('দুপুর'), findsOneWidget);
    expect(find.text('রাত'), findsOneWidget);
    expect(
      find.textContaining('এই তারিখের মিল ইতোমধ্যে তোলা হয়েছে'),
      findsOneWidget,
    );
    expect(find.text('এই তারিখের মিল তোলা হয়ে গেছে'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
