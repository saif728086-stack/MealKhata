import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/app/app.dart';
import 'package:mealkhata/core/invite_link.dart';
import 'package:mealkhata/core/pending_invite.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/domain/auth_repository.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedInMockAuthRepository extends MockAuthRepository {
  @override
  AuthUser? get restoredUser => const AuthUser(
    id: 'mock-user',
    name: 'পরীক্ষামূলক ব্যবহারকারী',
    email: 'mock@example.com',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PendingInvite.clear();
  });

  group('inviteCodeFromUri', () {
    test('parses current and older app links', () {
      expect(
        inviteCodeFromUri(Uri.parse('miladdajoin://join/SP5LRG')),
        'SP5LRG',
      );
      expect(inviteCodeFromUri(Uri.parse('miladda://join/sp5lrg')), 'SP5LRG');
    });

    test('parses the website join link', () {
      expect(
        inviteCodeFromUri(
          Uri.parse('https://miladda.rayhanabedin.tech/join/SP5LRG'),
        ),
        'SP5LRG',
      );
    });

    test('ignores Supabase auth-callback and other links', () {
      expect(
        inviteCodeFromUri(Uri.parse('miladda://auth-callback?code=abc')),
        isNull,
      );
      expect(
        inviteCodeFromUri(Uri.parse('https://example.com/join/SP5LRG')),
        isNull,
      );
      expect(inviteCodeFromUri(Uri.parse('miladdajoin://join/x')), isNull);
      expect(
        inviteCodeFromUri(Uri.parse('miladdajoin://other/SP5LRG')),
        isNull,
      );
    });
  });

  testWidgets('warm invite link while signed in opens join screen, not login', (
    tester,
  ) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    await tester.pumpWidget(
      MilAddaApp(
        authRepository: _SignedInMockAuthRepository(),
        messRepository: MockMessRepository(),
        accountsRepository: MockAccountsRepository(),
        inviteLinkStream: links.stream,
        initialInviteLink: () async => null,
      ),
    );
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pumpAndSettle();

    links.add(Uri.parse('miladdajoin://join/SP5LRG'));
    await tester.pumpAndSettle();

    // Join screen with the code prefilled.
    expect(find.text('SP5LRG'), findsOneWidget);
    expect(PendingInvite.code, 'SP5LRG');

    // Same link again: no duplicate join screen pushed.
    links.add(Uri.parse('miladdajoin://join/SP5LRG'));
    await tester.pumpAndSettle();
    expect(find.text('SP5LRG'), findsOneWidget);
  });

  testWidgets(
    'warm invite link while signed out goes to login and keeps code',
    (tester) async {
      final links = StreamController<Uri>.broadcast();
      addTearDown(links.close);
      await tester.pumpWidget(
        MilAddaApp(
          authRepository: MockAuthRepository(),
          messRepository: MockMessRepository(),
          accountsRepository: MockAccountsRepository(),
          inviteLinkStream: links.stream,
          initialInviteLink: () async => null,
        ),
      );
      await tester.pump(const Duration(milliseconds: 2800));
      await tester.pumpAndSettle();

      links.add(Uri.parse('https://miladda.rayhanabedin.tech/join/SP5LRG'));
      await tester.pumpAndSettle();

      expect(find.text('আবার স্বাগতম'), findsWidgets);
      // Code kept, so login continues to the join screen.
      expect(PendingInvite.code, 'SP5LRG');
      expect(await PendingInvite.routeAfterLogin('/dashboard'), '/join/SP5LRG');
    },
  );

  testWidgets('auth-callback link is ignored', (tester) async {
    final links = StreamController<Uri>.broadcast();
    addTearDown(links.close);
    await tester.pumpWidget(
      MilAddaApp(
        authRepository: _SignedInMockAuthRepository(),
        messRepository: MockMessRepository(),
        accountsRepository: MockAccountsRepository(),
        inviteLinkStream: links.stream,
        initialInviteLink: () async => null,
      ),
    );
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pumpAndSettle();

    links.add(Uri.parse('miladda://auth-callback?code=abc'));
    await tester.pumpAndSettle();

    expect(PendingInvite.code, isNull);
    expect(find.text('SP5LRG'), findsNothing);
  });
}
