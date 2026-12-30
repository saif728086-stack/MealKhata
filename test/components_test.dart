import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/theme/app_theme.dart';
import 'package:mealkhata/core/widgets/widgets.dart';

/// Wraps a widget in the real app theme for component tests.
Widget wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  );
}

void main() {
  testWidgets('primary button shows label and handles tap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      wrap(
        AppPrimaryButton(label: 'সংরক্ষণ করুন', onPressed: () => tapped = true),
      ),
    );

    expect(find.text('সংরক্ষণ করুন'), findsOneWidget);
    await tester.tap(find.text('সংরক্ষণ করুন'));
    expect(tapped, isTrue);
  });

  testWidgets('primary button blocks double tap while busy', (tester) async {
    var taps = 0;
    final gate = Completer<void>();
    await tester.pumpWidget(
      wrap(
        AppPrimaryButton(
          label: 'সংরক্ষণ করুন',
          onPressed: () async {
            taps++;
            await gate.future;
          },
        ),
      ),
    );
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await tester.pump();
    expect(find.byType(LogoRingLoading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();
    expect(taps, 1);
    gate.complete();
    await tester.pump();
    expect(find.text('সংরক্ষণ করুন'), findsOneWidget);
  });

  testWidgets('primary button shows spinner while loading', (tester) async {
    await tester.pumpWidget(
      wrap(
        const AppPrimaryButton(
          label: 'সংরক্ষণ করুন',
          onPressed: null,
          isLoading: true,
        ),
      ),
    );

    expect(find.byType(LogoRingLoading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('সংরক্ষণ করুন'), findsNothing);
  });

  testWidgets('secondary button shows label and handles tap', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      wrap(AppSecondaryButton(label: 'বাতিল', onPressed: () => tapped = true)),
    );

    await tester.tap(find.text('বাতিল'));
    expect(tapped, isTrue);
  });

  testWidgets('card and section heading render their content', (tester) async {
    await tester.pumpWidget(
      wrap(
        const Column(
          children: [
            SectionHeading(title: 'সদস্যগণ', subtitle: 'মোট সদস্যের তালিকা'),
            AppCard(child: Text('কার্ডের ভেতরের লেখা')),
          ],
        ),
      ),
    );

    expect(find.text('সদস্যগণ'), findsOneWidget);
    expect(find.text('মোট সদস্যের তালিকা'), findsOneWidget);
    expect(find.text('কার্ডের ভেতরের লেখা'), findsOneWidget);
  });

  testWidgets('empty state shows icon, title, message and action', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        EmptyState(
          icon: Icons.people_outline,
          title: 'কোনো সদস্য নেই',
          message: 'সদস্য যোগ করলেই এখানে দেখা যাবে।',
          action: AppPrimaryButton(label: 'সদস্য যোগ করুন', onPressed: () {}),
        ),
      ),
    );

    expect(find.byIcon(Icons.people_outline), findsOneWidget);
    expect(find.text('কোনো সদস্য নেই'), findsOneWidget);
    expect(find.text('সদস্য যোগ করুন'), findsOneWidget);
  });

  testWidgets('loading indicator shows logo ring and message', (tester) async {
    await tester.pumpWidget(
      wrap(const AppLoadingIndicator(message: 'লোড হচ্ছে...')),
    );

    expect(find.byType(LogoRingLoading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('লোড হচ্ছে...'), findsOneWidget);
  });

  testWidgets('error state shows message and retry handles tap', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      wrap(
        ErrorState(
          title: 'কিছু একটা সমস্যা হয়েছে',
          message: 'তথ্য লোড করা যায়নি।',
          onRetry: () => retried = true,
        ),
      ),
    );

    expect(find.text('কিছু একটা সমস্যা হয়েছে'), findsOneWidget);
    await tester.tap(find.text('আবার চেষ্টা করুন'));
    expect(retried, isTrue);
  });

  testWidgets('text field accepts Bengali input', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      wrap(
        AppTextField(
          label: 'মেসের নাম',
          hint: 'যেমন: বন্ধু মেস',
          controller: controller,
        ),
      ),
    );

    expect(find.text('মেসের নাম'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'বন্ধু মেস');
    expect(controller.text, 'বন্ধু মেস');
  });
}
