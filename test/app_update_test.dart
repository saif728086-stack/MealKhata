import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/app_update.dart';

void main() {
  group('compareVersions', () {
    test('newer, older, equal', () {
      expect(compareVersions('1.0.2', '1.0.1'), 1);
      expect(compareVersions('1.0.0', '1.0.1'), -1);
      expect(compareVersions('1.0.1', '1.0.1'), 0);
      expect(compareVersions('1.1', '1.0.9'), 1);
      expect(compareVersions('2.0.0', '1.9.9'), 1);
      expect(compareVersions('1.0', '1.0.0'), 0);
    });
  });

  group('AppUpdateInfo.isNewer', () {
    AppUpdateInfo info(String version, int code) => AppUpdateInfo(
      version: version,
      versionCode: code,
      apkUrl: 'https://example.com/app.apk',
    );

    test('higher versionCode is newer', () {
      expect(info('1.0.2', appVersionCode + 1).isNewer, isTrue);
    });

    test('same version is not newer', () {
      expect(info(appVersion, appVersionCode).isNewer, isFalse);
    });

    test('older versionCode is not newer', () {
      expect(info('9.9.9', appVersionCode - 1).isNewer, isFalse);
    });

    test('fromJson parses worker format', () {
      final parsed = AppUpdateInfo.fromJson({
        'version': '9.9.9',
        'versionCode': 99,
        'apkUrl': 'https://example.com/mil-adda.apk',
        'notes': 'নতুন কিছু',
      });
      expect(parsed.version, '9.9.9');
      expect(parsed.versionCode, 99);
      expect(parsed.notes, 'নতুন কিছু');
      expect(parsed.isNewer, isTrue);
    });
  });
}
