import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/pending_invite.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PendingInvite.clear();
  });

  test('saved invite code survives and routes to join after login', () async {
    await PendingInvite.save(' sp5lrg ');
    expect(PendingInvite.code, 'SP5LRG');
    expect(await PendingInvite.routeAfterLogin('/dashboard'), '/join/SP5LRG');
  });

  test('no pending invite routes to fallback', () async {
    expect(await PendingInvite.routeAfterLogin('/dashboard'), '/dashboard');
  });

  test('clear removes the pending invite', () async {
    await PendingInvite.save('ABC123');
    await PendingInvite.clear();
    expect(await PendingInvite.load(), isNull);
    expect(await PendingInvite.routeAfterLogin('/dashboard'), '/dashboard');
  });
}
