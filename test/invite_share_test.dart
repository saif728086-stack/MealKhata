import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/invite_share.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:mealkhata/features/mess/presentation/mess_details_screen.dart';

/// Invite sharing (Rayhan, 2026-12-31): the সদস্য যোগ করুন
/// button opens the share sheet (WhatsApp/Messenger) with
/// the join link + mess code; the small copy button beside
/// it keeps the old copy flow.
void main() {
  test('share text carries mess name, join link and code', () {
    final text = inviteShareText(messName: 'Future engineer', code: 'SP5LRG');
    expect(text, contains('Future engineer'));
    expect(text, contains('https://miladda.rayhanabedin.tech/join/SP5LRG'));
    expect(text, contains('মেস কোড: SP5LRG'));
  });

  testWidgets('add member card has share button and copy button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MessDetailsScreen(
          controller: MessController(MockMessRepository()),
          mess: const Mess(
            id: 'm1',
            name: 'Future engineer',
            code: 'SP5LRG',
            myRole: MessRole.manager,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('যোগ দেওয়ার লিংক পাঠান'), findsOneWidget);
    expect(find.byIcon(Icons.share_outlined), findsOneWidget);
    expect(find.byTooltip('লিংক কপি করুন'), findsOneWidget);
    expect(find.text('যোগ দেওয়ার লিংক কপি করুন'), findsNothing);

    await tester.tap(find.byTooltip('লিংক কপি করুন'));
    await tester.pumpAndSettle();
    expect(clipboardText, 'https://miladda.rayhanabedin.tech/join/SP5LRG');
    expect(find.text('লিংক কপি হয়েছে'), findsOneWidget);
  });
}
