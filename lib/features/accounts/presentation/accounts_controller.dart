import 'package:material_ui/material_ui.dart';

import '../domain/accounts.dart';

class AccountsController extends ChangeNotifier {
  AccountsController(this._repository);

  final AccountsRepository _repository;

  DashboardSummary _summary = const DashboardSummary();
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  DashboardSummary get summary => _summary;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  Future<void> loadSummary(String messId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _summary = await _repository.summary(messId, DateTime.now());
      _errorMessage = null;
    } on AccountsFailure catch (failure) {
      _errorMessage = failure.message;
    } catch (_) {
      _errorMessage = 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।';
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
    } catch (_) {
      _errorMessage = 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।';
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> addMeal(String messId, String userId, double quantity) => _save(
    () => _repository.addMeal(
      messId: messId,
      userId: userId,
      quantity: quantity,
      date: DateTime.now(),
    ),
    messId,
  );

  Future<bool> addMeals(
    String messId,
    List<MealInput> meals, {
    DateTime? date,
  }) => _save(
    () => _repository.addMeals(
      messId: messId,
      meals: meals,
      date: date ?? DateTime.now(),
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
      _repository.notifications(messId);

  Future<List<AccountEntry>> history(String messId) =>
      _repository.history(messId);

  Future<DetailedMonth> detailedMonth(String messId) =>
      _repository.detailedMonth(messId, DateTime.now());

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

  Future<List<MemberBalance>> memberBalances(String messId) =>
      _repository.memberBalances(messId, DateTime.now());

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
