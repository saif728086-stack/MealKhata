import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Manager approve/reject must show on an already-open duty
/// list instantly — no leaving and re-entering the screen.
void main() {
  test('duty screen subscribes realtime + silent poll fallback', () {
    final source = File(
      'lib/features/community/presentation/community_screens.dart',
    ).readAsStringSync();
    final duty = source.substring(source.indexOf('class _DutyScreenState'));
    expect(duty, contains("table: 'bazar_duties'"));
    expect(duty, contains('Timer.periodic'));
    expect(duty, contains('_refreshSilently'));
    expect(duty, contains('_load(silent: true)'));
    // Silent refresh must not flash the skeleton or error.
    expect(duty, contains('if (mounted && !silent)'));
    // Cleanup on dispose.
    expect(duty, contains('_pollTimer?.cancel()'));
    expect(duty, contains('removeChannel(channel)'));
  });

  _liveDataEverywhere();

  test('realtime publication migration recorded', () {
    final migration = File(
      'supabase/migrations/'
      '20261230000030_bazar_duty_realtime_publication.sql',
    ).readAsStringSync();
    expect(migration, contains('supabase_realtime'));
    expect(migration, contains("'bazar_duties'"));
  });
}

void _liveDataEverywhere() {
  test('every data screen live-refreshes silently', () {
    String read(String path) => File(path).readAsStringSync();
    final screens = {
      'home/badges':
          'lib/features/dashboard/presentation/dashboard_screen.dart',
      'history/report':
          'lib/features/accounts/presentation/history_report_screens.dart',
      'detailed':
          'lib/features/accounts/presentation/detailed_account_screen.dart',
      'add entry': 'lib/features/accounts/presentation/add_entry_screen.dart',
      'notice/notifications/duty':
          'lib/features/community/presentation/community_screens.dart',
      'members': 'lib/features/mess/presentation/mess_members_screen.dart',
      'manager panel':
          'lib/features/mess/presentation/manager_panel_screen.dart',
      'meal request': 'lib/features/mess/presentation/meal_request_screen.dart',
      'my mess': 'lib/features/mess/presentation/my_mess_screen.dart',
      'profile': 'lib/features/auth/presentation/profile_screen.dart',
    };
    for (final entry in screens.entries) {
      final source = read(entry.value);
      expect(source, contains('LiveRefresher'), reason: entry.key);
      expect(source, contains('_live.start'), reason: entry.key);
      expect(source, contains('_live.dispose()'), reason: entry.key);
    }
    final helper = read('lib/core/live_refresh.dart');
    expect(helper, contains('Timer.periodic'));
    expect(helper, contains('if (_busy) return'));
  });
}
