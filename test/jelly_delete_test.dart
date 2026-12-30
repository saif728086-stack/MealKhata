import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/widgets/jelly_delete.dart';

void main() {
  testWidgets('jelly melt collapses and undo regrows', (tester) async {
    var gone = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                JellyDelete(
                  gone: gone,
                  child: const SizedBox(
                    height: 80,
                    child: Text('অন্যান্য খরচ — rafi'),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => gone = !gone),
                  child: const Text('toggle'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('অন্যান্য খরচ — rafi'), findsOneWidget);
    final full = tester.getSize(find.byType(JellyDelete)).height;
    expect(full, 80);

    await tester.tap(find.text('toggle'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Mid-melt the card is still there, squashing down.
    expect(find.text('অন্যান্য খরচ — rafi'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getSize(find.byType(JellyDelete)).height, lessThan(2));

    await tester.tap(find.text('toggle'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.getSize(find.byType(JellyDelete)).height, 80);
  });

  testWidgets('animations off lands instantly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: JellyDelete(
              gone: true,
              child: SizedBox(height: 80, child: Text('card')),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(JellyDelete)).height, lessThan(2));
  });
}
