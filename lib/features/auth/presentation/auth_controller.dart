import 'package:material_ui/material_ui.dart';

import '../domain/auth_repository.dart';

/// State layer for authentication screens.
///
/// Screens call these methods; the controller owns loading and
/// error state and talks to the injected [AuthRepository].
/// Duplicate submissions while a request is running are ignored.
class AuthController extends ChangeNotifier {
  AuthController(this._repository);

  final AuthRepository _repository;

  bool _isLoading = false;
  String? _errorMessage;
  AuthUser? _currentUser;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  AuthUser? get currentUser => _currentUser;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Returns true on success. On failure, [errorMessage] holds a
  /// Bengali message for the screen to show.
  Future<bool> signIn({required String email, required String password}) {
    return _run(() async {
      _currentUser = await _repository.signIn(
        email: email.trim(),
        password: password,
      );
    });
  }

  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) {
    return _run(() async {
      _currentUser = await _repository.signUp(
        name: name.trim(),
        email: email.trim(),
        password: password,
      );
    });
  }

  Future<bool> sendPasswordReset({required String email}) {
    return _run(() => _repository.sendPasswordReset(email: email.trim()));
  }

  Future<bool> signOut() {
    return _run(() async {
      await _repository.signOut();
      _currentUser = null;
    });
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_isLoading) {
      return false;
    }
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on AuthFailure catch (failure) {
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
