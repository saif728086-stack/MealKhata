import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/network_error.dart';
import '../../../core/offline_cache.dart';
import '../../../core/retry.dart';
import '../../../core/utils/bangla_date.dart';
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

  /// Accounting period being viewed instead of a calendar
  /// month, e.g. a period closed mid-month whose figures the
  /// calendar view can no longer reach. Null = calendar month.
  AccountingPeriod? _selectedPeriod;
  AccountingPeriod? get selectedPeriod => _selectedPeriod;
  bool get hasSelectedPeriod => _selectedPeriod != null;

  static DateTime _monthStart(DateTime d) => DateTime(d.year, d.month);

  /// A closed period is never the current month, even when it
  /// shares the current calendar month with the open period.
  bool get isCurrentMonth =>
      !(_selectedPeriod?.isClosed ?? false) &&
      _selectedMonth == _monthStart(DateTime.now());

  String get _monthKey =>
      '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}';

  /// Cache/state key of the current view. A picked period keys
  /// by its own id so its figures never overwrite (or read) the
  /// calendar month's cached figures.
  String get _viewKey =>
      _selectedPeriod != null ? 'period_${_selectedPeriod!.id}' : _monthKey;

  /// Views [period] (null clears back to the calendar month).
  /// The viewed month follows the period's start so the month
  /// arrows step from there.
  void selectPeriod(AccountingPeriod? period) {
    _selectedPeriod = period;
    if (period != null) _selectedMonth = _monthStart(period.startDate);
    notifyListeners();
  }

  /// Views a calendar month, clearing any picked period.
  /// Returns false for a future month.
  bool selectMonth(DateTime month) {
    final next = _monthStart(month);
    if (next.isAfter(_monthStart(DateTime.now()))) return false;
    _selectedPeriod = null;
    _selectedMonth = next;
    notifyListeners();
    return true;
  }

  /// All periods of the mess, newest first, for the picker.
  Future<List<AccountingPeriod>> periods(String messId) =>
      withRetry(() => _repository.periods(messId), maxAttempts: 2);

  /// `বন্ধ মাস: 1 ডিসেম্বর 2026 – 28 ডিসেম্বর 2026`, or for the
  /// open period `চলমান মাস: 28 ডিসেম্বর 2026 – এখন পর্যন্ত`.
  static String periodLabel(AccountingPeriod period) {
    final end = period.endDate;
    return period.isClosed
        ? 'বন্ধ মাস: ${formatBanglaDate(period.startDate)}'
              '${end != null ? ' – ${formatBanglaDate(end)}' : ''}'
        : 'চলমান মাস: ${formatBanglaDate(period.startDate)} – এখন পর্যন্ত';
  }

  /// Short form for the dashboard month pill: just `বন্ধ মাস`
  /// or `চলমান মাস`. The full date range stays in
  /// [periodLabel] for screen/report titles.
  static String periodShortLabel(AccountingPeriod period) =>
      period.isClosed ? 'বন্ধ মাস' : 'চলমান মাস';

  /// Label of the current view for the month pill: month name
  /// only (no year) for a calendar month, short period label
  /// otherwise, so the pill text can stay big and readable.
  String get viewLabel => _selectedPeriod != null
      ? periodShortLabel(_selectedPeriod!)
      : banglaMonthName(_selectedMonth);

  /// Label of the current view for screen/report titles.
  String get viewFullLabel => _selectedPeriod != null
      ? periodLabel(_selectedPeriod!)
      : formatBanglaMonth(_selectedMonth);

  /// Moves the viewed month by [delta] months, clearing any
  /// picked period. Returns false when the move would go past
  /// the current month. Stepping forward from a closed period
  /// in the current calendar month lands back on the চলমান
  /// (open) month instead of being blocked as future.
  bool changeMonth(int delta) {
    final current = _monthStart(DateTime.now());
    if (_selectedPeriod != null && delta > 0 && _selectedMonth == current) {
      _selectedPeriod = null;
      notifyListeners();
      return true;
    }
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    if (next.isAfter(current)) return false;
    _selectedPeriod = null;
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

  /// Load generations: rapid month/tab switching plus the
  /// live poll can run several loads at once; only the
  /// newest may write state, so a slow old load can never
  /// overwrite fresh amounts (zero/stale flash, 2026-12-30).
  int _summaryGeneration = 0;
  int _balancesGeneration = 0;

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
    final key = '${messId}_$_viewKey';
    final month = _selectedMonth;
    final periodId = _selectedPeriod?.id;
    final generation = ++_summaryGeneration;
    bool current() => generation == _summaryGeneration && _summaryKey == key;
    if (_summaryKey != key) {
      _summaryKey = key;
      // Keep the previous amounts on screen until the new
      // view lands — resetting to zero flashed 0 everywhere
      // while switching around (user glitch, 2026-12-30).
      _summaryFromCache = false;
      _summaryErrorMessage = null;
    }
    _isLoading = true;
    notifyListeners();
    try {
      final loaded = await withRetry(
        () => _repository.summary(messId, month, periodId: periodId),
        maxAttempts: 2,
        baseDelay: firstLoadBaseDelay,
        attemptTimeout: firstLoadAttemptTimeout,
        lastAttemptTimeout: firstLoadLastAttemptTimeout,
      );
      if (!current()) return;
      _summary = loaded;
      _summaryFromCache = false;
      _hasLoadedSummary = true;
      _summaryErrorMessage = null;
      _errorMessage = null;
      OfflineCache.save('summary_$key', _summary.toJson());
    } catch (error) {
      if (!current()) return;
      final cached = await OfflineCache.read('summary_$key');
      if (!current()) return;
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
      if (generation == _summaryGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// One write at a time: a double-tap (or a second tap
  /// during the meal screen's pre-save re-check, before the
  /// button disables) must never insert the same হিসাব
  /// twice. [allowConcurrent] is only for the delete-undo
  /// commit on screen exit, where several hidden rows are
  /// deleted in one loop.
  Future<bool> _save(
    Future<void> Function() action,
    String messId, {
    bool allowConcurrent = false,
  }) async {
    if (_isSaving && !allowConcurrent) return false;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action().timeout(writeTimeout);
      await loadSummary(messId);
      return true;
    } on TimeoutException {
      _errorMessage = slowWriteMessage;
      return false;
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
    if (_isSaving) return false;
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

  /// Members who already have meals on [date]; empty on error
  /// (the server unique index still guards the insert).
  Future<Set<String>> mealUserIdsOnDate(String messId, DateTime date) async {
    try {
      return await _repository.mealUserIdsOnDate(messId, date);
    } catch (_) {
      return const {};
    }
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

  Future<bool> updateMealEntry(
    String messId, {
    required String entryId,
    required double breakfast,
    required double lunch,
    required double dinner,
  }) => _save(
    () => _repository.updateMealEntry(
      entryId: entryId,
      breakfast: breakfast,
      lunch: lunch,
      dinner: dinner,
    ),
    messId,
  );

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

  /// Badge counts only: one capped attempt, no retry backoff,
  /// so a failing feed never delays the dashboard behind it.
  Future<List<MessNotification>> notificationsForBadge(String messId) =>
      withTimeout(() => _repository.notifications(messId));

  /// Today's bazar duties for the dashboard banner. Decoration,
  /// not accounting: a failed load hides the banner instead of
  /// blocking or erroring the dashboard.
  List<BazarDuty> _todayBazarDuties = const [];
  List<BazarDuty> get todayBazarDuties => _todayBazarDuties;

  Future<void> loadTodayBazarDuties(String messId) async {
    try {
      _todayBazarDuties = await withRetry(
        () => _repository.bazarDutiesOn(messId, DateTime.now()),
        maxAttempts: 2,
      );
    } catch (_) {
      _todayBazarDuties = const [];
    }
    notifyListeners();
  }

  /// Assignee tapped `বাজার হয়েছে` on the banner/duty list.
  /// Optimistically flips today's banner to অপেক্ষমাণ, then
  /// reloads the real status; false + [errorMessage] on
  /// failure (including the status columns not being live).
  final Set<String> _dutyActionsInFlight = {};

  Future<bool> requestBazarDutyConfirm(
    String messId,
    String dutyId, {
    double? leftoverAmount,
  }) async {
    if (!_dutyActionsInFlight.add('confirm:$dutyId')) return false;
    _errorMessage = null;
    try {
      await _repository
          .requestBazarDutyConfirm(dutyId, leftoverAmount: leftoverAmount)
          .timeout(writeTimeout);
      _todayBazarDuties = [
        for (final duty in _todayBazarDuties)
          duty.id == dutyId
              ? duty.copyWith(status: BazarDuty.statusConfirmRequested)
              : duty,
      ];
      notifyListeners();
      await loadTodayBazarDuties(messId);
      return true;
    } on TimeoutException {
      _errorMessage = slowWriteMessage;
      notifyListeners();
      return false;
    } on AccountsFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    } finally {
      _dutyActionsInFlight.remove('confirm:$dutyId');
    }
  }

  /// Manager approved/rejected a pending confirm request.
  Future<bool> decideBazarDutyConfirm(
    String messId,
    String dutyId, {
    required bool approve,
  }) async {
    if (!_dutyActionsInFlight.add('decide:$dutyId')) return false;
    _errorMessage = null;
    try {
      await _repository
          .decideBazarDutyConfirm(dutyId, approve: approve)
          .timeout(writeTimeout);
      await loadTodayBazarDuties(messId);
      return true;
    } on TimeoutException {
      _errorMessage = slowWriteMessage;
      notifyListeners();
      return false;
    } on AccountsFailure catch (failure) {
      _errorMessage = failure.message;
      notifyListeners();
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      notifyListeners();
      return false;
    } finally {
      _dutyActionsInFlight.remove('decide:$dutyId');
    }
  }

  /// History of the viewed period/month, following the same
  /// selection as the dashboard/detailed view: a picked period
  /// by its id, otherwise the selected calendar month (whose
  /// current month resolves to the open period in the
  /// repository, like [detailedMonth]).
  Future<List<AccountEntry>> history(String messId) => withRetry(
    () => _repository.history(
      messId,
      _selectedMonth,
      periodId: _selectedPeriod?.id,
    ),
  );

  Future<DetailedMonth> detailedMonth(String messId) async {
    try {
      final value = await withRetry(
        () => _repository.detailedMonth(
          messId,
          _selectedMonth,
          periodId: _selectedPeriod?.id,
        ),
        maxAttempts: 2,
      );
      _detailedFromCache = false;
      OfflineCache.save('detailed_${messId}_$_viewKey', value.toJson());
      return value;
    } catch (_) {
      final cached = await OfflineCache.read('detailed_${messId}_$_viewKey');
      if (cached is Map) {
        _detailedFromCache = true;
        notifyListeners();
        return DetailedMonth.fromJson(Map<String, dynamic>.from(cached));
      }
      rethrow;
    }
  }

  Future<bool> deleteEntryById(String messId, String table, String id) => _save(
    () => _repository.deleteEntry(table, id),
    messId,
    allowConcurrent: true,
  );

  Future<bool> updateEntryAmount(
    String messId,
    String table,
    String id,
    double amount,
  ) => _save(() => _repository.updateEntryAmount(table, id, amount), messId);

  Future<bool> deleteEntry(String messId, AccountEntry entry) =>
      _save(() => _repository.deleteEntry(entry.table, entry.id), messId);

  Future<List<MemberBalance>> memberBalances(String messId) async {
    final key = '${messId}_$_viewKey';
    final month = _selectedMonth;
    final periodId = _selectedPeriod?.id;
    final generation = ++_balancesGeneration;
    bool current() => generation == _balancesGeneration && _balancesKey == key;
    if (_balancesKey != key) {
      _balancesKey = key;
      // Keep previous balances until the new view lands;
      // no zero/empty flash while switching.
      _balancesFromCache = false;
      _balancesErrorMessage = null;
    }
    _isLoadingBalances = true;
    notifyListeners();
    try {
      final rows = await withRetry(
        () => _repository.memberBalances(messId, month, periodId: periodId),
        maxAttempts: 2,
        baseDelay: firstLoadBaseDelay,
        attemptTimeout: firstLoadAttemptTimeout,
        lastAttemptTimeout: firstLoadLastAttemptTimeout,
      );
      if (current()) {
        _memberBalances = rows;
        _balancesFromCache = false;
        _hasLoadedBalances = true;
        _balancesErrorMessage = null;
        OfflineCache.save('balances_$key', [
          for (final row in rows) row.toJson(),
        ]);
      }
      return rows;
    } catch (error) {
      if (!current()) return _memberBalances;
      final cached = await OfflineCache.read('balances_$key');
      if (!current()) return _memberBalances;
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
      if (generation == _balancesGeneration) {
        _isLoadingBalances = false;
        notifyListeners();
      }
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
