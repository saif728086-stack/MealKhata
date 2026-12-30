// Public `note:` params feed private `_note` fields whose
// getter hides internal markers, so initializing formals
// cannot be used for them.
// ignore_for_file: prefer_initializing_formals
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

  Map<String, dynamic> toJson() => {
    'member_count': memberCount,
    'total_meals': totalMeals,
    'total_bazar': totalBazar,
    'total_deposits': totalDeposits,
    'total_expenses': totalExpenses,
    'meal_rate': mealRate,
    'mess_balance': messBalance,
    'my_meals': myMeals,
    'my_deposits': myDeposits,
    'my_cost': myCost,
    'my_balance': myBalance,
  };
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
    this.memberName = '',
    this.breakfast,
    this.lunch,
    this.dinner,
    this.shareNames = const [],
  });
  final String id;
  final String table;
  final String title;
  final double amount;
  final String date;

  /// Whose entry this is: meal/deposit member, bazar buyer,
  /// expense creator. Empty when unknown.
  final String memberName;

  /// Meal entries only: সকাল/দুপুর/রাত breakdown for the
  /// detail sheet. Null for other entry kinds.
  final double? breakfast;
  final double? lunch;
  final double? dinner;

  /// Shared অন্যান্য খরচ only: names of everyone the expense
  /// is split between. Empty for other entry kinds and for
  /// a single-person expense.
  final List<String> shareNames;

  bool get isSharedExpense => shareNames.length > 1;

  /// Name history should show for this entry. For an expense
  /// this is the person whose name it was charged to (the
  /// single share member, same source as বিস্তারিত হিসাব
  /// একক খরচ), NOT the creator in [memberName] — a manager
  /// adding an expense for someone else must not make every
  /// history card show the manager's name.
  String get subjectName => table == 'expenses' && shareNames.length == 1
      ? shareNames.first
      : memberName;

  /// Per-person share of a shared expense.
  double get perPersonShare =>
      shareNames.isEmpty ? amount : amount / shareNames.length;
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

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'name': name,
    'role': role,
    'meals': meals,
    'deposits': deposits,
    'cost': cost,
    'balance': balance,
    'avatar_url': avatarUrl,
  };

  factory MemberBalance.fromJson(Map<String, dynamic> json) => MemberBalance(
    userId: json['user_id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    role: json['role'] as String? ?? 'member',
    meals: (json['meals'] as num?)?.toDouble() ?? 0,
    deposits: (json['deposits'] as num?)?.toDouble() ?? 0,
    cost: (json['cost'] as num?)?.toDouble() ?? 0,
    balance: (json['balance'] as num?)?.toDouble() ?? 0,
    avatarUrl: json['avatar_url'] as String?,
  );
}

/// One accounting period (মাস) of a mess. Periods are not tied
/// to calendar months: a manager can close one mid-month and
/// start the next the same day, so a closed period can share a
/// calendar month with the open one. Entries carry the period
/// they belong to, which is how a closed period stays viewable.
class AccountingPeriod {
  const AccountingPeriod({
    required this.id,
    required this.startDate,
    this.messId = '',
    this.endDate,
    this.closedAt,
    this.status = 'open',
  });

  final String id;
  final String messId;
  final DateTime startDate;

  /// Null while the period is still open.
  final DateTime? endDate;

  /// Exact close moment (date + time), null while open.
  final DateTime? closedAt;

  /// `open` or `closed`.
  final String status;

  bool get isOpen => status == 'open';
  bool get isClosed => status == 'closed';

  factory AccountingPeriod.fromJson(Map<String, dynamic> json) =>
      AccountingPeriod(
        id: json['id'] as String? ?? '',
        messId: json['mess_id'] as String? ?? '',
        startDate:
            DateTime.tryParse(json['start_date'] as String? ?? '') ??
            DateTime.now(),
        endDate: DateTime.tryParse(json['end_date'] as String? ?? ''),
        closedAt: DateTime.tryParse(json['closed_at'] as String? ?? ''),
        status: json['status'] as String? ?? 'open',
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'mess_id': messId,
    'start_date': startDate.toIso8601String(),
    'end_date': endDate?.toIso8601String(),
    'closed_at': closedAt?.toIso8601String(),
    'status': status,
  };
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
    this.type,
    this.actorId,
    this.actorName,
  });
  final String id;
  final String kind;
  final String title;
  final String body;
  final DateTime createdAt;

  /// Legacy `type` column; live rows may carry the real kind
  /// here while `kind` sits at its 'notice' default.
  final String? type;

  /// Who caused the notification, when the row records it.
  final String? actorId;
  final String? actorName;
}

/// One bazar duty assignment (`bazar_duties` row) with the
/// assignee's display name resolved from profiles.
///
/// Confirm flow: the assignee taps `বাজার হয়েছে`, which moves
/// [status] `pending_duty`/`rejected` -> `confirm_requested`;
/// a manager then approves (-> `completed`) or rejects
/// (-> `rejected`, assignee may ask again). The status columns
/// ship in a later migration; until then rows read back with
/// the [statusPendingDuty] default and the confirm actions
/// fail with a plain "database update হয়নি" message.
///
/// [bazarAmount] is the টাকা নিয়ে যাবে the manager handed over
/// with the duty (`bazar_duties.bazar_amount`, null when no
/// amount was set). Approving a duty with an amount adds that
/// amount once as a bazar entry for the assignee; the entry
/// carries [entryNote] so a retry/double-tap can recognise it
/// and never add it twice.
class BazarDuty {
  BazarDuty({
    required this.id,
    required this.userId,
    required this.date,
    this.name = '',
    String? note,
    this.status = statusPendingDuty,
    this.bazarAmount,
    this.leftoverAmount,
  }) : _note = note;

  static const String statusPendingDuty = 'pending_duty';
  static const String statusConfirmRequested = 'confirm_requested';
  static const String statusCompleted = 'completed';
  static const String statusRejected = 'rejected';

  final String id;
  final String userId;

  /// Duty day (local calendar date, time ignored).
  final DateTime date;

  /// Assignee name; empty when the profile lookup found none.
  final String name;
  final String? _note;

  /// Display note: internal markers hidden.
  String? get note => cleanEntryNote(_note);

  /// One of the `status*` constants above.
  final String status;

  /// টাকা নিয়ে যাবে set by the manager; null/0 = no amount,
  /// approving then adds no bazar entry.
  final double? bazarAmount;

  /// বেঁচে যাওয়া টাকা the assignee reported at বাজার হয়েছে
  /// confirm; on approve only bazarAmount - leftover is added
  /// as bazar expense, so the leftover stays in the mess.
  final double? leftoverAmount;

  double get netBazarAmount =>
      ((bazarAmount ?? 0) - (leftoverAmount ?? 0)).clamp(0, double.infinity);

  bool get hasAmount => (bazarAmount ?? 0) > 0;

  /// Note stamped on the auto-added bazar entry. The bracketed
  /// duty id is the once-only marker the repository (and the
  /// server trigger in migration 00016) checks before adding.
  static String entryNoteFor(String dutyId) =>
      'বাজার ডিউটি থেকে যোগ হয়েছে [bazar-duty:$dutyId]';

  String get entryNote => entryNoteFor(id);

  /// Parses the assign-dialog amount field. Empty is valid and
  /// means "no amount" `(null, true)`; Bangla digits and commas
  /// are accepted; anything else, or a value <= 0, is
  /// `(null, false)`.
  static (double?, bool) parseAmountInput(String raw) {
    const bangla = '০১২৩৪৫৬৭৮৯';
    var text = raw.trim();
    for (var i = 0; i < bangla.length; i++) {
      text = text.replaceAll(bangla[i], '$i');
    }
    text = text.replaceAll(',', '').replaceAll(' ', '');
    if (text.isEmpty) return (null, true);
    final amount = double.tryParse(text);
    if (amount == null || amount <= 0 || !amount.isFinite) {
      return (null, false);
    }
    return (amount, true);
  }

  String get displayName => name.trim().isEmpty ? 'সদস্য' : name.trim();

  bool get isConfirmRequested => status == statusConfirmRequested;
  bool get isCompleted => status == statusCompleted;
  bool get isRejected => status == statusRejected;

  /// The assignee may (re-)ask for confirmation.
  bool get canRequestConfirm =>
      status == statusPendingDuty || status == statusRejected;

  /// Short Bangla status for chips/banners.
  String get statusLabel => switch (status) {
    statusConfirmRequested => 'অপেক্ষমাণ',
    statusCompleted => 'সম্পন্ন',
    statusRejected => 'বাতিল',
    _ => 'বাকি আছে',
  };

  BazarDuty copyWith({
    String? status,
    double? bazarAmount,
    double? leftoverAmount,
  }) => BazarDuty(
    id: id,
    userId: userId,
    date: date,
    name: name,
    note: note,
    status: status ?? this.status,
    bazarAmount: bazarAmount ?? this.bazarAmount,
    leftoverAmount: leftoverAmount ?? this.leftoverAmount,
  );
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'date': date.toIso8601String(),
    'breakfast': breakfast,
    'lunch': lunch,
    'dinner': dinner,
    'quantity': quantity,
  };

  factory MealDayEntry.fromJson(Map<String, dynamic> json) => MealDayEntry(
    id: json['id'] as String? ?? '',
    userId: json['user_id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    breakfast: (json['breakfast'] as num?)?.toDouble() ?? 0,
    lunch: (json['lunch'] as num?)?.toDouble() ?? 0,
    dinner: (json['dinner'] as num?)?.toDouble() ?? 0,
    quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
  );
}

/// Removes internal markers (e.g. `[bazar-duty:<uuid>]`, the
/// once-only stamp on auto-added bazar entries) from a note
/// before it is shown anywhere — card, detail sheet, PDF,
/// notification. The stored note keeps the marker; only the
/// display text is cleaned.
String? cleanEntryNote(String? note) {
  if (note == null) return null;
  final cleaned = note
      .replaceAll(RegExp(r'\s*\[bazar-duty:[^\]]*\]'), '')
      .trim();
  return cleaned.isEmpty ? null : cleaned;
}

class DepositEntry {
  DepositEntry({
    required this.id,
    required this.userId,
    required this.name,
    required this.amount,
    required this.date,
    String? note,
  }) : _note = note;
  final String id;
  final String userId;
  final String name;
  final double amount;
  final DateTime date;
  final String? _note;

  /// Display note: internal markers hidden.
  String? get note => cleanEntryNote(_note);

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'name': name,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
  };

  factory DepositEntry.fromJson(Map<String, dynamic> json) => DepositEntry(
    id: json['id'] as String? ?? '',
    userId: json['user_id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    note: json['note'] as String?,
  );
}

class BazarEntry {
  BazarEntry({
    required this.id,
    required this.buyerId,
    required this.buyerName,
    required this.amount,
    required this.date,
    String? note,
  }) : _note = note;
  final String id;
  final String buyerId;
  final String buyerName;
  final double amount;
  final DateTime date;
  final String? _note;

  /// Display note: internal markers hidden.
  String? get note => cleanEntryNote(_note);

  Map<String, dynamic> toJson() => {
    'id': id,
    'buyer_id': buyerId,
    'buyer_name': buyerName,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
  };

  factory BazarEntry.fromJson(Map<String, dynamic> json) => BazarEntry(
    id: json['id'] as String? ?? '',
    buyerId: json['buyer_id'] as String? ?? '',
    buyerName: json['buyer_name'] as String? ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    note: json['note'] as String?,
  );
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'category': category,
    'date': date.toIso8601String(),
    'share_user_ids': shareUserIds,
    'share_names': shareNames,
  };

  factory ExpenseEntry.fromJson(Map<String, dynamic> json) => ExpenseEntry(
    id: json['id'] as String? ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    category: json['category'] as String? ?? 'অন্যান্য',
    date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
    shareUserIds: [
      for (final v in (json['share_user_ids'] as List? ?? const []))
        v.toString(),
    ],
    shareNames: [
      for (final v in (json['share_names'] as List? ?? const [])) v.toString(),
    ],
  );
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

  Map<String, dynamic> toJson() => {
    'meals': [for (final e in meals) e.toJson()],
    'deposits': [for (final e in deposits) e.toJson()],
    'bazars': [for (final e in bazars) e.toJson()],
    'expenses': [for (final e in expenses) e.toJson()],
  };

  factory DetailedMonth.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String key) => [
      for (final v in (json[key] as List? ?? const []))
        if (v is Map) Map<String, dynamic>.from(v),
    ];
    return DetailedMonth(
      meals: [for (final r in rows('meals')) MealDayEntry.fromJson(r)],
      deposits: [for (final r in rows('deposits')) DepositEntry.fromJson(r)],
      bazars: [for (final r in rows('bazars')) BazarEntry.fromJson(r)],
      expenses: [for (final r in rows('expenses')) ExpenseEntry.fromJson(r)],
    );
  }
}

abstract interface class AccountsRepository {
  /// All accounting periods of the mess, newest first, so a
  /// closed period can be picked and viewed again.
  Future<List<AccountingPeriod>> periods(String messId);

  /// When [periodId] is given the figures are that period's,
  /// whatever calendar month [month] names; otherwise they are
  /// the calendar month's (the open period for the current one).
  Future<DetailedMonth> detailedMonth(
    String messId,
    DateTime month, {
    String? periodId,
  });
  Future<void> updateEntryAmount(String table, String id, double amount);
  Future<DashboardSummary> summary(
    String messId,
    DateTime month, {
    String? periodId,
  });
  Future<void> addMeal({
    required String messId,
    required String userId,
    required double quantity,
    required DateTime date,
  });

  /// Member ids who already have a meal entry on [date]
  /// (meal add is once per member per date).
  Future<Set<String>> mealUserIdsOnDate(String messId, DateTime date);

  /// Batch meal entry: one row per member with total > 0.
  Future<void> addMeals({
    required String messId,
    required List<MealInput> meals,
    required DateTime date,
  });

  /// Edit one existing meal entry's সকাল/দুপুর/রাত values.
  Future<void> updateMealEntry({
    required String entryId,
    required double breakfast,
    required double lunch,
    required double dinner,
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

  /// Entries of the viewed period/month only, newest first.
  /// When [periodId] is given they are that period's, whatever
  /// calendar month [month] names; otherwise they are the
  /// calendar month's (the open period for the current one,
  /// like [detailedMonth], so a period closed mid-month never
  /// mixes into the চলমান history).
  Future<List<AccountEntry>> history(
    String messId,
    DateTime month, {
    String? periodId,
  });
  Future<void> deleteEntry(String table, String id);
  Future<List<MemberBalance>> memberBalances(
    String messId,
    DateTime month, {
    String? periodId,
  });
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

  /// Bazar duties scheduled on [date] (one calendar day) for
  /// the dashboard banner. Empty when nobody has duty that day.
  Future<List<BazarDuty>> bazarDutiesOn(String messId, DateTime date);

  /// Assignee: `বাজার হয়েছে` — asks a manager to confirm the
  /// duty is done (`pending_duty`/`rejected` ->
  /// `confirm_requested`). Throws [AccountsFailure] with a
  /// plain message when the status columns are not live yet.
  Future<void> requestBazarDutyConfirm(String dutyId, {double? leftoverAmount});

  /// Manager: assign a bazar duty, optionally with the
  /// টাকা নিয়ে যাবে [amount] saved to `bazar_amount`.
  Future<void> assignBazarDuty({
    required String messId,
    required String userId,
    required DateTime date,
    double? amount,
  });

  /// Manager: approve ([approve] true -> `completed`) or
  /// reject (-> `rejected`) a `confirm_requested` duty.
  /// Approving a duty that carries a `bazar_amount` adds that
  /// amount once as a bazar entry for the assignee (checked
  /// against the [BazarDuty.entryNote] marker, so a double-tap
  /// or an already-completed duty never adds it twice).
  Future<void> decideBazarDutyConfirm(String dutyId, {required bool approve});

  /// Manager: complete a phone-less (offline) member's duty
  /// directly (`pending_duty`/`rejected` -> `completed`).
  /// The assignee has no phone to tap `বাজার হয়েছে`, so the
  /// request step can never happen; the manager confirms on
  /// their behalf, with the same leftover-amount flow and
  /// the same once-only bazar entry as an approval. Needs
  /// migration 00034 live; before that it fails plainly.
  Future<void> completeOfflineBazarDuty(
    String dutyId, {
    double? leftoverAmount,
  });
}

class AccountsFailure implements Exception {
  const AccountsFailure(this.message);
  final String message;
}
