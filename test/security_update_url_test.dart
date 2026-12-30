import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/app_update.dart';

void main() {
  test('update APK only from trusted hosts', () {
    expect(
      isTrustedApkUrl(
        'https://github.com/saif728086-stack/MealKhata/releases/download/v1.0.0-test/mil-adda.apk',
      ),
      isTrue,
    );
    expect(isTrustedApkUrl('https://miladda.rayhanabedin.tech/x.apk'), isTrue);
    expect(isTrustedApkUrl('https://evil.example/x.apk'), isFalse);
    expect(
      isTrustedApkUrl(
        'http://github.com/saif728086-stack/MealKhata/releases/download/x',
      ),
      isFalse,
    );
    expect(
      isTrustedApkUrl('https://github.com/other/repo/releases/download/x'),
      isFalse,
    );
  });
}
