import 'package:flutter_test/flutter_test.dart';
import 'package:mealkhata/features/accounts/domain/accounts.dart';

void main() {
  group('calculation engine (blueprint fixture)', () {
    // 5 members, bazar 18000, meals 300, rate 60,
    // shared expenses 5000 split equally = 1000 each.
    test('Rahim: 60 meals, deposit 5000, balance 400', () {
      final s = calculateSummary(
        memberCount: 5,
        totalMeals: 300,
        totalBazar: 18000,
        totalDeposits: 23500,
        totalExpenses: 5000,
        myMeals: 60,
        myDeposits: 5000,
      );
      expect(s.mealRate, 60);
      expect(s.myCost, 4600);
      expect(s.myBalance, 400);
      expect(s.messBalance, 500);
    });

    test('Karim: 55 meals, deposit 4000, balance -300', () {
      final s = calculateSummary(
        memberCount: 5,
        totalMeals: 300,
        totalBazar: 18000,
        totalDeposits: 23500,
        totalExpenses: 5000,
        myMeals: 55,
        myDeposits: 4000,
      );
      expect(s.myBalance, -300);
    });

    test('zero meals does not divide by zero', () {
      final s = calculateSummary(
        memberCount: 2,
        totalMeals: 0,
        totalBazar: 1000,
        totalDeposits: 2000,
        totalExpenses: 0,
        myMeals: 0,
        myDeposits: 1000,
      );
      expect(s.mealRate, 0);
      expect(s.myBalance, 1000);
    });
  });
}
