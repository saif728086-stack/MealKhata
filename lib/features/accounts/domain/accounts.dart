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

class AccountEntry {
  const AccountEntry({
    required this.id,
    required this.table,
    required this.title,
    required this.amount,
    required this.date,
  });
  final String id;
  final String table;
  final String title;
  final double amount;
  final String date;
}

class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.name,
    required this.role,
    required this.meals,
    required this.deposits,
    required this.cost,
    required this.balance,
    this.avatarUrl,
  });
  final String userId;
  final String name;
  final String role;
  final double meals;
  final double deposits;
  final double cost;
  final double balance;
  final String? avatarUrl;
}

/// One member's meal for one day, split by সকাল/দুপুর/রাত.
class MealInput {
  const MealInput({
    required this.userId,
    this.breakfast = 0,
    this.lunch = 0,
    this.dinner = 0,
  });
  final String userId;
  final double breakfast;
  final double lunch;
  final double dinner;
  double get total => breakfast + lunch + dinner;
}

/// One row of the auto notification feed.
class MessNotification {
  const MessNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.createdAt,
  });
  final String id;
  final String kind;
  final String title;
  final String body;
  final DateTime createdAt;
}

/// One meal entry row for the বিস্তারিত হিসাব table.
class MealDayEntry {
  const MealDayEntry({
    required this.id,
    required this.userId,
    required this.name,
    required this.date,
    this.breakfast = 0,
    this.lunch = 0,
    this.dinner = 0,
    this.quantity = 0,
  });
  final String id;
  final String userId;
  final String name;
  final DateTime date;
  final double breakfast;
  final double lunch;
  final double dinner;
  final double quantity;
  double get total => quantity > 0 ? quantity : breakfast + lunch + dinner;
}

class DepositEntry {
  const DepositEntry({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    required this.date,
    this.note,
  });
  final String id;
  final String userId;
  final String name;
  final double amount;
  final DateTime date;
  final String? note;
}

class BazarEntry {
  const BazarEntry({
    required this.id,
    required this.buyerId,
    required this.buyerName,
    required this.amount,
    required this.date,
    this.note,
  });
  final String id;
  final String buyerId;
  final String buyerName;
  final double amount;
  final DateTime date;
  final String? note;
}

class ExpenseEntry {
  const ExpenseEntry({
    required this.id,
    required this.amount,
    required this.category,
    required this.date,
    this.shareUserIds = const [],
    this.shareNames = const [],
  });
  final String id;
  final double amount;
  final String category;
  final DateTime date;

  /// Empty = split among all active members.
  final List<String> shareUserIds;
  final List<String> shareNames;
  bool get isSingle => shareUserIds.length == 1;
}

/// Everything the বিস্তারিত হিসাব screen shows for one month.
class DetailedMonth {
  const DetailedMonth({
    this.meals = const [],
    this.deposits = const [],
    this.bazars = const [],
    this.expenses = const [],
  });
  final List<MealDayEntry> meals;
  final List<DepositEntry> deposits;
  final List<BazarEntry> bazars;
  final List<ExpenseEntry> expenses;
}

abstract interface class AccountsRepository {
  Future<DetailedMonth> detailedMonth(String messId, DateTime month);
  Future<void> updateEntryAmount(String table, String id, double amount);
  Future<DashboardSummary> summary(String messId, DateTime month);
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  });

  /// Batch meal entry: one row per member with total > 0.
  Future<void> addMeals({
    required String messId,
    required List<MealInput> meals,
    required DateTime date,
  });
  Future<void> addBazar({
    required String messId,
    required double amount,
    String? note,
    String? buyerId,
    bool depositAsBuyer = false,
    required DateTime date,
  });
  Future<void> addDeposit({
    required String messId,
    required String userId,
    required double amount,
    String? note,
    required DateTime date,
  });
  Future<List<AccountEntry>> history(String messId);
  Future<void> deleteEntry(String table, String id);
  Future<List<MemberBalance>> memberBalances(String messId, DateTime month);
  Future<bool> monthClosed(String messId, DateTime month);
  Future<void> setMonthStatus(String messId, DateTime month, bool closed);
  Future<void> removeMember(String messId, String userId);
  Future<void> setMemberRole(String messId, String userId, String role);
  Future<void> addExpense({
    required String messId,
    required double amount,
    required String category,
    List<String> shareUserIds = const [],
    required DateTime date,
  });
  Future<List<MessNotification>> notifications(String messId);
}

class AccountsFailure implements Exception {
  const AccountsFailure(this.message);
  final String message;
}
