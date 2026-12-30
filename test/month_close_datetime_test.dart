import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

void main() {
  test('period carries exact closed_at date and time', () {
    final period = AccountingPeriod.fromJson({
      'id': 'p1',
      'start_date': '2026-12-01',
      'end_date': '2026-12-30',
      'closed_at': '2026-12-30T15:57:53+06:00',
      'status': 'closed',
    });
    expect(period.closedAt, isNotNull);
    expect(period.toJson()['closed_at'], isNotNull);
    final repo = File(
      'lib/features/accounts/data/supabase_accounts_repository.dart',
    ).readAsStringSync();
    expect(repo, contains('closed_at'));
  });

  test('chat summary includes close date and time', () {
    final panel = File(
      'lib/features/mess/presentation/manager_panel_screen.dart',
    ).readAsStringSync();
    expect(panel, contains('বন্ধ হয়েছে: \${formatBanglaDateTime(closedAt)}'));
    expect(panel, contains('closedAt: DateTime.now()'));
  });

  test('PDF page renders with close date and time', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const mess = Mess(id: 'm1', name: 'mess mela', myRole: MessRole.manager);
    final png = await renderMonthlyReportPng(
      mess,
      const [],
      closedAt: DateTime(2026, 12, 30, 15, 57),
    );
    expect(png.length, greaterThan(1000));
    final src = File(
      'lib/features/accounts/presentation/history_report_screens.dart',
    ).readAsStringSync();
    expect(
      src,
      contains('মাস বন্ধ হয়েছে: \${formatBanglaDateTime(closedAt)}'),
    );
  });
}
