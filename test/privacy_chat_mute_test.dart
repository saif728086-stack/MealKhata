import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/auth/presentation/privacy_policy_screen.dart';
import 'package:mealkhata/features/auth/presentation/profile_screen.dart';

void main() {
  testWidgets('profile privacy policy opens in-app page', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          authController: AuthController(MockAuthRepository()),
          mess: null,
        ),
      ),
    );
    await tester.pump();
    // Chat mute no longer hides in profile.
    expect(find.text('চ্যাট নোটিফিকেশন'), findsNothing);
    await tester.scrollUntilVisible(find.text('প্রাইভেসি পলিসি'), 200);
    await tester.tap(find.text('প্রাইভেসি পলিসি'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
    expect(find.textContaining('বিক্রি করা হয় না'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('miladda.rayhanabedin.tech/privacy'),
      200,
    );
    expect(
      find.textContaining('miladda.rayhanabedin.tech/privacy'),
      findsOneWidget,
    );
  });

  test('chat mute icon sits top right in mess chat header', () {
    final source = File(
      'lib/features/community/presentation/community_screens.dart',
    ).readAsStringSync();
    final headerStart = source.indexOf('widget.mess.name');
    final header = source.substring(
      headerStart,
      source.indexOf('bottomNavigationBar:', headerStart),
    );
    expect(header, contains("Key('chat-mute-toggle')"));
    expect(header, contains('Icons.notifications_off_outlined'));
    expect(header, contains('Icons.notifications_active_outlined'));
    // Mute is the last (rightmost) header action.
    expect(
      header.indexOf('chat-mute-toggle'),
      greaterThan(header.indexOf('Icons.refresh')),
    );
  });
}
