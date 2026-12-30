import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/push_notifications.dart';

void main() {
  test('logout clears token and suppresses re-save until login', () async {
    await PushNotifications.clearTokenOnLogout();
    expect(PushNotifications.lastToken, isNull);
    // A token refresh racing the logout must not re-save.
    expect(await PushNotifications.saveToken('stale-token'), isFalse);
    expect(PushNotifications.status, contains('Logout'));
  });

  test('signOut clears push token before auth sign-out', () {
    final repo = File('lib/features/auth/data/supabase_auth_repository.dart')
        .readAsStringSync();
    final clear = repo.indexOf('clearTokenOnLogout');
    final signOut = repo.indexOf('_client.auth.signOut()');
    expect(clear, greaterThanOrEqualTo(0));
    expect(signOut, greaterThan(clear));
    final push = File('lib/core/push_notifications.dart').readAsStringSync();
    expect(push, contains("'fcm_token': null"));
    expect(push, contains('deleteToken'));
  });

  test('token claim removes token from previous account', () {
    final push = File('lib/core/push_notifications.dart').readAsStringSync();
    expect(push, contains('claim_fcm_token'));
    final sql = File(
      'supabase/migrations/'
      '20261230000031_claim_fcm_token_single_account.sql',
    ).readAsStringSync();
    expect(sql, contains('security definer'));
    expect(sql, contains('fcm_token = null'));
    expect(sql, contains('id <> v_uid'));
    expect(sql, contains('to authenticated'));
  });
}
