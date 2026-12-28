import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/core/utils/amount_format.dart';

void main() {
  group('formatAmount', () {
    test('whole amounts drop the trailing .00', () {
      expect(formatAmount(3000), '3000');
      expect(formatAmount(10.00), '10');
      expect(formatAmount(0), '0');
      expect(formatAmount(-500), '-500');
    });

    test('one needed decimal stays, the trailing zero goes', () {
      expect(formatAmount(2.50), '2.5');
      expect(formatAmount(754.90), '754.9');
      expect(formatAmount(22.10), '22.1');
    });

    test('two needed decimals stay', () {
      expect(formatAmount(2897.22), '2897.22');
      expect(formatAmount(1284.31), '1284.31');
      expect(formatAmount(-0.78), '-0.78');
    });

    test('rounds to two decimals before trimming', () {
      expect(formatAmount(1.234), '1.23');
      expect(formatAmount(1.236), '1.24');
      expect(formatAmount(9.999), '10');
      expect(formatAmount(2.501), '2.5');
    });

    test('tiny negative rounding to zero is not -0', () {
      expect(formatAmount(-0.001), '0');
    });
  });
}
