import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/app/app.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';

void main() {
  testWidgets('app starts on the welcome screen', (tester) async {
    await tester.pumpWidget(MilAddaApp(authRepository: MockAuthRepository()));
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pumpAndSettle();

    expect(find.text('মিল আড্ডা'), findsOneWidget);
    expect(find.text('লগইন করুন'), findsOneWidget);
    expect(find.text('নতুন অ্যাকাউন্ট খুলুন'), findsOneWidget);
  });
}
