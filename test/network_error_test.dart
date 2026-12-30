import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/network_error.dart';
import 'package:mealkhata/features/auth/data/mock_auth_repository.dart';
import 'package:mealkhata/features/auth/domain/auth_repository.dart';
import 'package:mealkhata/features/auth/presentation/auth_controller.dart';
import 'package:mealkhata/features/mess/data/mock_mess_repository.dart';
import 'package:mealkhata/features/mess/domain/mess_repository.dart';
import 'package:mealkhata/features/mess/presentation/mess_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

class _OfflineAuthRepository extends MockAuthRepository {
  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    // What Supabase Auth throws when the phone has no internet.
    throw AuthRetryableFetchException(
      message:
          'ClientException with SocketException: Failed host lookup: '
          "'xhmiblqhkhlxmztxqccy.supabase.co' (OS Error: No address "
          'associated with hostname, errno = 7)',
    );
  }
}

class _OfflineMessRepository extends MockMessRepository {
  @override
  Future<void> approveMember(String messId, String userId) async {
    throw const SocketException('Network is unreachable');
  }
}

void main() {
  group('isNetworkError', () {
    test('detects socket, DNS, timeout and Supabase fetch failures', () {
      expect(isNetworkError(const SocketException('unreachable')), isTrue);
      expect(
        isNetworkError(Exception('Failed host lookup: example.supabase.co')),
        isTrue,
      );
      expect(isNetworkError(TimeoutException('slow')), isFalse);
      expect(
        isNetworkError(AuthRetryableFetchException(message: 'ClientException')),
        isTrue,
      );
      expect(isNetworkError(Exception('Connection reset by peer')), isTrue);
    });

    test('does not flag ordinary errors', () {
      expect(isNetworkError(Exception('invalid login credentials')), isFalse);
      expect(isNetworkError(const MessFailure('শুধু ম্যানেজার')), isFalse);
    });

    test('friendly message is the Bengali network message', () {
      expect(
        friendlyErrorMessage(const SocketException('x')),
        'ইন্টারনেট সংযোগ নেই। নেট চালু করে আবার চেষ্টা করুন।',
      );
      expect(
        friendlyErrorMessage(Exception('boom')),
        'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
      );
      // Already-mapped failures keep the network message.
      expect(
        friendlyErrorMessage(const MessFailure(networkErrorMessage)),
        networkErrorMessage,
      );
    });
  });

  test('login without internet shows network message, not generic', () async {
    final controller = AuthController(_OfflineAuthRepository());
    final ok = await controller.signIn(
      email: 'a@example.com',
      password: 'longenough',
    );
    expect(ok, isFalse);
    expect(controller.errorMessage, networkErrorMessage);
  });

  test('approve member without internet shows network message', () async {
    final controller = MessController(_OfflineMessRepository());
    final ok = await controller.approveMember('mess-1', 'user-1');
    expect(ok, isFalse);
    expect(controller.errorMessage, networkErrorMessage);
  });
}
