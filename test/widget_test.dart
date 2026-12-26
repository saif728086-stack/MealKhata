import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/app/app.dart';

void main() {
  testWidgets('shows the MealKhata dashboard empty state', (tester) async {
    await tester.pumpWidget(const MealKhataApp());

    // AppBar shows the Bengali app name.
    expect(find.text('মিলখাতা'), findsOneWidget);

    // Welcome message and section heading are visible.
    expect(find.text('মিলখাতায় স্বাগতম'), findsOneWidget);
    expect(find.text('আমার মেস'), findsOneWidget);

    // Empty state explains that no mess exists yet, with the
    // (currently disabled) create-mess button.
    expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsOneWidget);
    expect(find.text('মেস তৈরি করুন'), findsOneWidget);
  });
}
