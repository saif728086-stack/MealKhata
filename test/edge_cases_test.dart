import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mealkhata/core/live_refresh.dart';
import 'package:mealkhata/core/network_error.dart';
import 'package:mealkhata/features/accounts/data/supabase_accounts_repository.dart';
import 'package:mealkhata/features/accounts/presentation/accounts_controller.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/domain/auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';

class _SlowAccounts extends MockAccountsRepository {
  int depositCalls = 0;
  final gate = Completer<void>();

  @override
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    String? note,
    required DateTime date,
  }) async {
    depositCalls++;
    await gate.future;
  }
}

class _SlowMess extends MockMessRepository {
  int approveCalls = 0;
  final gate = Completer<void>();

  @override
  Future<void> approveMember(String messId, String userId) async {
    approveCalls++;
    await gate.future;
  }
}

class _SessionAuth extends MockAuthRepository {
  final controller = StreamController<AuthUser?>.broadcast();
  AuthUser? restored = const AuthUser(
    id: 'u1',
    name: 'Rayhan',
    email: 'r@example.com',
  );

  @override
  Stream<AuthUser?> get authStateChanges => controller.stream;

  @override
  AuthUser? get restoredUser => restored;

  @override
  Future<void> signOut() async {
    restored = null;
    controller.add(null);
  }
}

void main() {
  group('session expired', () {
    test('401/JWT errors map to the session message, not generic', () {
      expect(isSessionExpiredError(Exception('PGRST301 JWT expired')), isTrue);
      expect(
        friendlyErrorMessage(Exception('Invalid Refresh Token')),
        sessionExpiredMessage,
      );
      // RLS permission errors are not a dead session.
      expect(isSessionExpiredError(Exception('permission denied')), isFalse);
    });

    test('session dying under a signed-in user flags expiry', () async {
      final repo = _SessionAuth();
      final auth = AuthController(repo);
      addTearDown(auth.dispose);
      repo.restored = null;
      repo.controller.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(auth.sessionExpired, isTrue);
      expect(auth.currentUser, isNull);
      expect(auth.errorMessage, sessionExpiredMessage);
    });

    test('intentional logout is not flagged as expiry', () async {
      final repo = _SessionAuth();
      final auth = AuthController(repo);
      addTearDown(auth.dispose);
      expect(await auth.signOut(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(auth.sessionExpired, isFalse);
    });

    test('null event before any login is ignored', () async {
      final repo = _SessionAuth()..restored = null;
      final auth = AuthController(repo);
      addTearDown(auth.dispose);
      repo.controller.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(auth.sessionExpired, isFalse);
    });
  });

  group('double-tap duplicate', () {
    test('second deposit while saving never reaches the server', () async {
      final repo = _SlowAccounts();
      final accounts = AccountsController(repo);
      final first = accounts.addDeposit('m1', 'u1', 500);
      final second = await accounts.addDeposit('m1', 'u1', 500);
      expect(second, isFalse);
      expect(repo.depositCalls, 1);
      repo.gate.complete();
      expect(await first, isTrue);
      expect(repo.depositCalls, 1);
    });

    test('second approve of same member is ignored', () async {
      final repo = _SlowMess();
      final mess = MessController(repo);
      final first = mess.approveMember('m1', 'u1');
      final second = await mess.approveMember('m1', 'u1');
      expect(second, isFalse);
      expect(repo.approveCalls, 1);
      repo.gate.complete();
      await first;
      expect(repo.approveCalls, 1);
    });
  });

  testWidgets('live refresh skips ticks while backgrounded', (tester) async {
    var calls = 0;
    final live = LiveRefresher();
    addTearDown(live.dispose);
    live.start(() async => calls++, interval: const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 160));
    final foregroundCalls = calls;
    expect(foregroundCalls, greaterThan(0));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 220));
    expect(calls, foregroundCalls);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 160));
    expect(calls, greaterThan(foregroundCalls));
  });
}
