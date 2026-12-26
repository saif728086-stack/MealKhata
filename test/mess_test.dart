import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/app/app.dart';
import 'package:mealkhata/core/utils/validators.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';

Future<void> pumpApp(WidgetTester tester, MessRepository repository) async {
  await tester.pumpWidget(
    MilAddaApp(
      authRepository: MockAuthRepository(),
      messRepository: repository,
    ),
  );
  await tester.pumpAndSettle();
}

/// Logs in with the mock auth repository and opens আমার মেস.
Future<void> openMyMess(WidgetTester tester) async {
  await tester.tap(find.text('লগইন করুন'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'ইমেইল'),
    'user@example.com',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'পাসওয়ার্ড'),
    'longenough',
  );
  await tester.tap(find.widgetWithText(FilledButton, 'লগইন করুন'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('মেস তৈরি করুন'));
  await tester.pumpAndSettle();
}

void main() {
  group('Validators', () {
    test('mess name validation', () {
      expect(Validators.messName(''), 'মেসের নাম দিন');
      expect(Validators.messName('   '), 'মেসের নাম দিন');
      expect(Validators.messName('বন্ধু মেস'), isNull);
    });

    test('mess code validation', () {
      expect(Validators.messCode(''), 'মেস কোড দিন');
      expect(Validators.messCode('ab'), 'সঠিক মেস কোড দিন');
      expect(Validators.messCode('কোড ১২৩'), 'সঠিক মেস কোড দিন');
      expect(Validators.messCode('AB12-CD'), isNull);
      expect(Validators.messCode('abcd1234'), isNull);
    });
  });

  group('Mess roles', () {
    test('owner, admin and member have Bengali labels', () {
      expect(MessRole.owner.labelBn, 'মালিক');
      expect(MessRole.admin.labelBn, 'অ্যাডমিন');
      expect(MessRole.member.labelBn, 'সদস্য');
    });
  });

  group('My Mess screen', () {
    testWidgets('shows empty state and both actions', (tester) async {
      await pumpApp(tester, MockMessRepository());
      await openMyMess(tester);
      expect(find.text('আমার মেস'), findsOneWidget);
      expect(find.text('এখনো কোনো মেস তৈরি করা হয়নি'), findsOneWidget);
      expect(find.text('মেস তৈরি করুন'), findsOneWidget);
      expect(find.text('মেসে যোগ দিন'), findsOneWidget);
    });

    testWidgets('navigates to create and join screens', (tester) async {
      await pumpApp(tester, MockMessRepository());
      await openMyMess(tester);
      await tester.tap(find.text('মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      expect(find.text('মেসের নাম'), findsOneWidget);
      expect(find.text('মেসের ঠিকানা (ঐচ্ছিক)'), findsOneWidget);
      expect(find.text('বিবরণ (ঐচ্ছিক)'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      expect(find.text('মেস কোড'), findsOneWidget);
    });
  });

  group('Create mess', () {
    testWidgets('empty name shows Bengali validation', (tester) async {
      final repository = MockMessRepository();
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      expect(find.text('মেসের নাম দিন'), findsOneWidget);
      expect(repository.createCalls, 0);
    });

    testWidgets('optional fields may stay empty', (tester) async {
      final repository = MockMessRepository();
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'মেসের নাম'),
        'বন্ধু মেস',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      expect(find.text('মেস তৈরি হয়েছে'), findsOneWidget);
      await tester.tap(find.text('ঠিক আছে'));
      await tester.pumpAndSettle();
      expect(repository.createCalls, 1);
      expect(find.text('আমার মেস'), findsOneWidget);
      expect(find.text('বন্ধু মেস'), findsOneWidget);
    });

    testWidgets('loading state blocks duplicate submission', (tester) async {
      final repository = MockMessRepository(delay: const Duration(seconds: 2));
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'মেসের নাম'),
        'বন্ধু মেস',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'মেস তৈরি করুন'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(repository.createCalls, 1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('ঠিক আছে'));
      await tester.pumpAndSettle();
    });

    testWidgets('failure shows Bengali error banner', (tester) async {
      final repository = MockMessRepository(
        failure: const MessFailure(
          'মেসের সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।',
        ),
      );
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'মেসের নাম'),
        'বন্ধু মেস',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'মেস তৈরি করুন'));
      await tester.pumpAndSettle();
      expect(
        find.text('মেসের সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।'),
        findsOneWidget,
      );
    });
  });

  group('Join mess', () {
    testWidgets('empty and invalid code show Bengali validation', (
      tester,
    ) async {
      final repository = MockMessRepository();
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      expect(find.text('মেস কোড দিন'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'মেস কোড'),
        'ab',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      expect(find.text('সঠিক মেস কোড দিন'), findsOneWidget);
      expect(repository.joinCalls, 0);
    });

    testWidgets('valid code joins through mock repository', (tester) async {
      final repository = MockMessRepository();
      await pumpApp(tester, repository);
      await openMyMess(tester);
      await tester.tap(find.text('মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'মেস কোড'),
        'AB12-CD',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'মেসে যোগ দিন'));
      await tester.pumpAndSettle();
      expect(repository.joinCalls, 1);
      expect(find.text('আমার মেস'), findsOneWidget);
    });
  });
}
