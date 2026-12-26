import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/app/app.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';

void main() {
  testWidgets('app starts on the welcome screen', (tester) async {
    await tester.pumpWidget(MealKhataApp(authRepository: MockAuthRepository()));

    expect(find.text('মিলখাতা'), findsOneWidget);
    expect(find.text('লগইন করুন'), findsOneWidget);
    expect(find.text('নতুন অ্যাকাউন্ট খুলুন'), findsOneWidget);
  });
}
