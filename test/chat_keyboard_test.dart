import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/features/community/presentation/community_screens.dart';

void main() {
  testWidgets('chat input stays above keyboard', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: true,
            body: const SizedBox.expand(),
            bottomNavigationBar: ChatInputBar(
              controller: TextEditingController(),
              onSend: () {},
            ),
          ),
        ),
      ),
    );
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    // Keyboard top is at y=500; input must end above it.
    expect(tester.getBottomLeft(field).dy, lessThanOrEqualTo(500));
  });

  testWidgets('emoji row inserts into the field', (tester) async {
    final controller = TextEditingController(text: 'হাই ');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: ChatInputBar(
            controller: controller,
            onSend: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('😂'));
    await tester.pump();
    expect(controller.text, 'হাই 😂');
  });
}
