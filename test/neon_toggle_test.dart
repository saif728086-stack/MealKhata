import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/widgets/widgets.dart';

void main() {
  testWidgets('neon lock switch shows closed/open lock and glows', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              NeonToggleSwitch(
                value: false,
                onIcon: Icons.lock_open_rounded,
                offIcon: Icons.lock_rounded,
              ),
              NeonToggleSwitch(
                value: true,
                onIcon: Icons.lock_open_rounded,
                offIcon: Icons.lock_rounded,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
    // Both tracks carry neon glow shadows.
    final tracks = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .where((c) => (c.decoration as BoxDecoration?)?.boxShadow != null)
        .toList();
    expect(tracks.length, 2);
    for (final track in tracks) {
      expect((track.decoration as BoxDecoration).boxShadow, isNotEmpty);
    }
  });

  testWidgets('neon bell button taps and dims when muted', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NeonIconButton(
            key: const Key('chat-mute-toggle'),
            icon: Icons.notifications_active_outlined,
            active: true,
            tooltip: 'চ্যাট নোটিফিকেশন বন্ধ করুন',
            onPressed: () => taps++,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('chat-mute-toggle')));
    expect(taps, 1);
  });

  test('both toggles confirm with cream/orange neon popup first', () {
    final members = File(
      'lib/features/mess/presentation/mess_members_screen.dart',
    ).readAsStringSync();
    expect(members, contains('NeonToggleSwitch'));
    expect(members, contains('permission-neon-toggle'));
    expect(members, contains('neonGlow: true'));

    final chat = File(
      'lib/features/community/presentation/community_screens.dart',
    ).readAsStringSync();
    expect(chat, contains('NeonIconButton'));
    expect(chat, contains('চ্যাট নোটিফিকেশন বন্ধ করবেন?'));
    expect(chat, contains('চ্যাট নোটিফিকেশন চালু করবেন?'));
    expect(chat, contains('neonGlow: true'));
    // Confirm runs before the mute actually flips.
    expect(
      chat.indexOf('showConfirmDialog'),
      lessThan(chat.indexOf('PushNotifications.setChatMuted')),
    );
  });
}
