import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';
import 'package:mealkhata/features/accounts/presentation/history_report_screens.dart';
import 'package:mealkhata/features/mess/domain/mess.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('monthly report renders as a PNG page (Bengali shaping)', () async {
    // Flutter test does not load pubspec fonts automatically; load
    // Hind Siliguri so the render shows real Bengali glyphs.
    final loader = FontLoader('HindSiliguri')
      ..addFont(rootBundle.load('assets/fonts/HindSiliguri-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf'));
    await loader.load();
    const mess = Mess(id: 'm1', name: 'mess mela');
    const rows = [
      MemberBalance(
        userId: 'u1',
        name: 'rafi',
        role: 'manager',
        meals: 9.5,
        deposits: 3000,
        cost: 1284.31,
        balance: 1715.69,
      ),
      MemberBalance(
        userId: 'u2',
        name: 'rakib',
        role: 'member',
        meals: 5,
        deposits: 777,
        cost: 754.90,
        balance: 22.10,
      ),
      MemberBalance(
        userId: 'u3',
        name: 'saif hasan',
        role: 'member',
        meals: 2.5,
        deposits: 460,
        cost: 460.78,
        balance: -0.78,
      ),
    ];

    final png = await renderMonthlyReportPng(mess, rows);

    // PNG signature.
    expect(png.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
    // A4 at 3x logical size: 1785 x 2526.
    final width = (png[16] << 24) | (png[17] << 16) | (png[18] << 8) | png[19];
    final height = (png[20] << 24) | (png[21] << 16) | (png[22] << 8) | png[23];
    expect(width, 1785);
    expect(height, 2526);
    expect(png.length, greaterThan(10000));

    // Kept for visual inspection of the Bengali shaping.
    await File('/tmp/miladda-report.png').writeAsBytes(png);
  });
}
