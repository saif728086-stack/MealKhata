import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/widgets/logo_ring_refresh.dart';

void main() {
  testWidgets('pull down shows logo ring and refreshes', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LogoRingRefreshIndicator(
            onRefresh: () async => refreshed++,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [SizedBox(height: 800, child: Text('হোম'))],
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(200, 200));
    await gesture.moveBy(const Offset(0, 120));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(refreshed, 1);
  });

  testWidgets('logo ring loading shows logo, no plain spinner', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LogoRingLoading())),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
  });
}
