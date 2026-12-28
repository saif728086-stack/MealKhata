import 'package:material_ui/material_ui.dart';

import '../../../core/network_error.dart';
import '../../../core/offline_cache.dart';
import '../../../core/retry.dart';
import '../domain/accounts.dart';

class AccountsController extends ChangeNotifier {
  AccountsController(this._repository);

  final AccountsRepository _repository;

  DashboardSummary _summary = const DashboardSummary();

  /// Month currently being viewed. Defaults to the current month;
  /// the user can step back to previous months but never forward
  /// past the current month.
  DateTime _selectedMonth = _monthStart(DateTime.now());
  DateTime get selectedMonth => _selectedMonth;

  static DateTime _monthStart(DateTime d) => DateTime(d.year, d.month);

  bool get isCurrentMonth => _selectedMonth == _monthStart(DateTime.now());

  String get _monthKey =>
      '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}';

  /// Moves the viewed month by [delta] months. Returns false when
  /// the move would go past the current month.
  bool changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    if (next.isAfter(_monthStart(DateTime.now()))) return false;
    _selectedMonth = next;
    notifyListeners();
    return true;
  }

  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  /// Summary load state is separate from save errors so the
  /// dashboard never presents the default zero summary as real
  /// data after a failed load.
  bool _hasLoadedSummary = false;
  String? _summaryErrorMessage;
  String? _summaryKey;

  bool get hasLoadedSummary => _hasLoadedSummary;
  String? get summaryErrorMessage => _summaryErrorMessage;
  bool get isLoadingSummary => _isLoading;

  /// Member-balance load state for the dashboard member section:
  /// loading, error, empty and loaded are distinct states.
  List<MemberBalance> _memberBalances = const [];
  bool _isLoadingBalances = false;
  bool _hasLoadedBalances = false;
  String? _balancesErrorMessage;
  String? _balancesKey;

  List<MemberBalance> get memberBalancesList => _memberBalances;
  bool get isLoadingBalances => _isLoadingBalances;
  bool get hasLoadedBalances => _hasLoadedBalances;
  String? get balancesErrorMessage => _balancesErrorMessage;

  DashboardSummary get summary => _summary;

  /// True when the summary on screen came from the offline cache
  /// because the network load failed.
  bool _summaryFromCache = false;
  bool get summaryFromCache => _summaryFromCache;

  /// True when the last detailed-month load fell back to cache.
  bool _detailedFromCache = false;
  bool get detailedFromCache => _detailedFromCache;

  /// True when member balances fell back to cache.
  bool _balancesFromCache = false;
  bool get balancesFromCache => _balancesFromCache;

  bool get isShowingCached =>
      _summaryFromCache || _detailedFromCache || _balancesFromCache;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  Future<void> loadSummary(String messId) async {
    final key = '${messId}_$_monthKey';
    if (_summaryKey != key) {
      _summaryKey = key;
      _summary = const DashboardSummary();
      _hasLoadedSummary = false;
      _summaryFromCache = false;
      _summaryErrorMessage = null;
    }
    _isLoading = true;
    notifyListeners();
    try {
      _summary = await withRetry(
        () => _repository.summary(messId, _selectedMonth),
        maxAttempts: 2,
      );
      _summaryFromCache = false;
      _hasLoadedSummary = true;
      _summaryErrorMessage = null;
      _errorMessage = null;
      OfflineCache.save('summary_${messId}_$_monthKey', _summary.toJson());
    } catch (error) {
      final cached = await OfflineCache.read('summary_${messId}_$_monthKey');
      if (cached is Map) {
        _summary = DashboardSummary.fromJson(Map<String, dynamic>.from(cached));
        _summaryFromCache = true;
        _hasLoadedSummary = true;
        _summaryErrorMessage = null;
        _errorMessage = null;
      } else {
        _summaryFromCache = false;
        _summaryErrorMessage = error is AccountsFailure
            ? error.message
            : friendlyErrorMessage(error);
        _errorMessage = _summaryErrorMessage;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> _save(Future<void> Function() action, String messId) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
      await loadSummary(messId);
      return true;
    } on AccountsFailure catch (failure) {
      _errorMessage = failure.message;
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Rayhan's rule (2026-12-28): no bazar, no meal. Meal rate is
  /// bazar ÷ meals, so a meal before any bazar in that month is
  /// meaningless. Checked against the entry date's month before
  /// insert; returns false (with the message set) when blocked.
  static const String bazarFirstMessage =
      'আগে বাজার যোগ করুন, তারপর মিল যোগ করা যাবে।';

  Future<bool> _hasBazarFor(String messId, DateTime date) async {
    // Fast path: the loaded summary already covers this month.
    if (_hasLoadedSummary &&
        _summaryKey ==
            '${messId}_${date.year}-'
                '${date.month.toString().padLeft(2, '0')}') {
      return _summary.totalBazar > 0;
    }
    final summary = await withTimeout(() => _repository.summary(messId, date));
    return summary.totalBazar > 0;
  }

  Future<bool> _addMealsGuarded(
    String messId,
    DateTime date,
    Future<void> Function() insert,
  ) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (!await _hasBazarFor(messId, date)) {
        _errorMessage = bazarFirstMessage;
        return false;
      }
    } on AccountsFailure catch (failure) {
      _errorMessage = failure.message;
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
    return _save(insert, messId);
  }

  Future<bool> addMeal(String messId, String userId, double quantity) {
    final date = DateTime.now();
    return _addMealsGuarded(
      messId,
      date,
      () => _repository.addMeal(
        messId: messId,
        userId: userId,
        quantity: quantity,
        date: date,
      ),
    );
  }

  Future<bool> addMeals(
    String messId,
    List<MealInput> meals, {
    DateTime? date,
  }) {
    final entryDate = date ?? DateTime.now();
    return _addMealsGuarded(
      messId,
      entryDate,
      () => _repository.addMeals(messId: messId, meals: meals, date: entryDate),
    );
  }

  Future<bool> addBazar(
    String messId,
    double amount,
    String? note, {
    String? buyerId,
    bool depositAsBuyer = false,
    DateTime? date,
  }) => _save(
    () => _repository.addBazar(
      messId: messId,
      amount: amount,
      note: note,
      buyerId: buyerId,
      depositAsBuyer: depositAsBuyer,
      date: date ?? DateTime.now(),
    ),
    messId,
  );

  Future<bool> addDeposit(
    String messId,
    String userId,
    double amount, {
    String? note,
    DateTime? date,
  }) => _save(
    () => _repository.addDeposit(
      messId: messId,
      userId: userId,
      amount: amount,
      note: note,
      date: date ?? DateTime.now(),
    ),
    messId,
  );

  Future<bool> addExpense(
    String messId,
    double amount,
    String category, {
    List<String> shareUserIds = const [],
    DateTime? date,
  }) => _save(
    () => _repository.addExpense(
      messId: messId,
      amount: amount,
      category: category,
      shareUserIds: shareUserIds,
      date: date ?? DateTime.now(),
    ),
    messId,
  );

  Future<List<MessNotification>> notifications(String messId) =>
      withRetry(() => _repository.notifications(messId));

  Future<List<AccountEntry>> history(String messId) =>
      withRetry(() => _repository.history(messId));

  Future<DetailedMonth> detailedMonth(String messId) async {
    try {
      final value = await withRetry(
        () => _repository.detailedMonth(messId, _selectedMonth),
        maxAttempts: 2,
      );
      _detailedFromCache = false;
      OfflineCache.save('detailed_${messId}_$_monthKey', value.toJson());
      return value;
    } catch (_) {
      final cached = await OfflineCache.read('detailed_${messId}_$_monthKey');
      if (cached is Map) {
        _detailedFromCache = true;
        notifyListeners();
        return DetailedMonth.fromJson(Map<String, dynamic>.from(cached));
      }
      rethrow;
    }
  }

  Future<bool> deleteEntryById(String messId, String table, String id) =>
      _save(() => _repository.deleteEntry(table, id), messId);

  Future<bool> updateEntryAmount(
    String messId,
    String table,
    String id,
    double amount,
  ) => _save(() => _repository.updateEntryAmount(table, id, amount), messId);

  Future<bool> deleteEntry(String messId, AccountEntry entry) =>
      _save(() => _repository.deleteEntry(entry.table, entry.id), messId);

  Future<List<MemberBalance>> memberBalances(String messId) async {
    final key = '${messId}_$_monthKey';
    if (_balancesKey != key) {
      _balancesKey = key;
      _memberBalances = const [];
      _hasLoadedBalances = false;
      _balancesFromCache = false;
      _balancesErrorMessage = null;
    }
    _isLoadingBalances = true;
    notifyListeners();
    try {
      final rows = await withRetry(
        () => _repository.memberBalances(messId, _selectedMonth),
        maxAttempts: 2,
      );
      _memberBalances = rows;
      _balancesFromCache = false;
      _hasLoadedBalances = true;
      _balancesErrorMessage = null;
      OfflineCache.save('balances_${messId}_$_monthKey', [
        for (final row in rows) row.toJson(),
      ]);
      return rows;
    } catch (error) {
      final cached = await OfflineCache.read('balances_${messId}_$_monthKey');
      if (cached is List) {
        final rows = [
          for (final v in cached)
            if (v is Map) MemberBalance.fromJson(Map<String, dynamic>.from(v)),
        ];
        _memberBalances = rows;
        _balancesFromCache = true;
        _hasLoadedBalances = true;
        _balancesErrorMessage = null;
        return rows;
      }
      _balancesFromCache = false;
      _balancesErrorMessage = error is AccountsFailure
          ? error.message
          : friendlyErrorMessage(error);
      rethrow;
    } finally {
      _isLoadingBalances = false;
      notifyListeners();
    }
  }

  /// Dashboard-friendly balances load: failure is kept in
  /// [balancesErrorMessage] for the member section error state
  /// instead of being thrown into a FutureBuilder.
  Future<void> loadMemberBalances(String messId) async {
    try {
      await memberBalances(messId);
    } catch (_) {
      // State already records the error for the UI.
    }
  }

  Future<bool> monthClosed(String messId) =>
      _repository.monthClosed(messId, DateTime.now());

  Future<bool> setMonthStatus(String messId, bool closed) => _save(
    () => _repository.setMonthStatus(messId, DateTime.now(), closed),
    messId,
  );

  Future<bool> removeMember(String messId, String userId) =>
      _save(() => _repository.removeMember(messId, userId), messId);

  Future<bool> setMemberRole(String messId, String userId, String role) =>
      _save(() => _repository.setMemberRole(messId, userId, role), messId);
}
