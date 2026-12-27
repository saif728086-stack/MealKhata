/// Monthly dashboard figures, calculated server-side.
///
/// Meal rate = total bazar / total meals (0 when no meals).
/// My balance = my deposits − my meal cost − shared expense share.
class DashboardSummary {
  const DashboardSummary({
    this.memberCount = 0,
    this.totalMeals = 0,
    this.totalBazar = 0,
    this.totalDeposits = 0,
    this.totalExpenses = 0,
    this.mealRate = 0,
    this.messBalance = 0,
    this.myMeals = 0,
    this.myDeposits = 0,
    this.myCost = 0,
    this.myBalance = 0,
  });

  final int memberCount;
  final double totalMeals;
  final double totalBazar;
  final double totalDeposits;
  final double totalExpenses;
  final double mealRate;
  final double messBalance;
  final double myMeals;
  final double myDeposits;
  final double myCost;
  final double myBalance;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    double num_(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return DashboardSummary(
      memberCount: (json['member_count'] as num?)?.toInt() ?? 0,
      totalMeals: num_('total_meals'),
      totalBazar: num_('total_bazar'),
      totalDeposits: num_('total_deposits'),
      totalExpenses: num_('total_expenses'),
      mealRate: num_('meal_rate'),
      messBalance: num_('mess_balance'),
      myMeals: num_('my_meals'),
      myDeposits: num_('my_deposits'),
      myCost: num_('my_cost'),
      myBalance: num_('my_balance'),
    );
  }
}

/// Pure calculation used by tests and previews; the server RPC
/// applies the same rules to real data.
DashboardSummary calculateSummary({
  required int memberCount,
  required double totalMeals,
  required double totalBazar,
  required double totalDeposits,
  required double totalExpenses,
  required double myMeals,
  required double myDeposits,
}) {
  final rate = totalMeals > 0 ? totalBazar / totalMeals : 0.0;
  final share = memberCount > 0 ? totalExpenses / memberCount : 0.0;
  final myCost = myMeals * rate + share;
  return DashboardSummary(
    memberCount: memberCount,
    totalMeals: totalMeals,
    totalBazar: totalBazar,
    totalDeposits: totalDeposits,
    totalExpenses: totalExpenses,
    mealRate: rate,
    messBalance: totalDeposits - totalBazar - totalExpenses,
    myMeals: myMeals,
    myDeposits: myDeposits,
    myCost: myCost,
    myBalance: myDeposits - myCost,
  );
}

abstract interface class AccountsRepository {
  Future<DashboardSummary> summary(String messId, DateTime month);
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  });
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    required DateTime date,
  });
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    required DateTime date,
  });
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    required DateTime date,
  });
}

class AccountsFailure implements Exception {
  const AccountsFailure(this.message);
  final String message;
}
