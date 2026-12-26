import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/app/app.dart';

void main() {
  testWidgets('shows the MealKhata foundation dashboard', (tester) async {
    await tester.pumpWidget(const MealKhataApp());

    // AppBar shows the Bengali app name.
    expect(find.text('মিলখাতা'), findsOneWidget);

    // Welcome message and placeholder dashboard card are visible.
    expect(find.text('মিলখাতায় স্বাগতম'), findsOneWidget);
    expect(find.text('ড্যাশবোর্ড'), findsOneWidget);
  });
}
