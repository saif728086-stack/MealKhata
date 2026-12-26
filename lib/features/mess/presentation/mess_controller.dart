import 'package:material_ui/material_ui.dart';

import '../domain/create_mess_use_case.dart';
import '../domain/join_mess_use_case.dart';
import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// State layer for mess creation and joining.
///
/// Holds loading/error state, blocks duplicate submission while a
/// request is in flight, and exposes the resulting mess on success
/// (possible only with the mock repository until Supabase lands).
class MessController extends ChangeNotifier {
  MessController(MessRepository repository)
    : _repository = repository,
      _createMess = CreateMessUseCase(repository),
      _joinMess = JoinMessUseCase(repository);

  final MessRepository _repository;
  final CreateMessUseCase _createMess;
  final JoinMessUseCase _joinMess;

  List<Mess> _myMesses = const [];
  bool _isLoadingMesses = false;

  List<Mess> get myMesses => _myMesses;
  bool get isLoadingMesses => _isLoadingMesses;

  Future<void> loadMyMesses() async {
    _isLoadingMesses = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _myMesses = await _repository.myMesses();
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
    } catch (_) {
      _errorMessage = 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।';
    } finally {
      _isLoadingMesses = false;
      notifyListeners();
    }
  }

  bool _isLoading = false;
  String? _errorMessage;
  Mess? _resultMess;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Mess? get resultMess => _resultMess;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> createMess({
    required String name,
    String? address,
    String? description,
  }) {
    return _run(
      () => _createMess(name: name, address: address, description: description),
    );
  }

  Future<bool> joinMess({required String code}) {
    return _run(() => _joinMess(code: code));
  }

  Future<bool> _run(Future<Mess> Function() action) async {
    if (_isLoading) {
      return false;
    }
    _isLoading = true;
    _errorMessage = null;
    _resultMess = null;
    notifyListeners();
    try {
      _resultMess = await action();
      return true;
    } on MessFailure catch (failure) {
      _errorMessage = failure.message;
      return false;
    } catch (_) {
      _errorMessage = 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
