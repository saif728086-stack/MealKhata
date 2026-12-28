import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/network_error.dart';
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
  String? _noticeMessage;
  AuthUser? _currentUser;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Good-news message (e.g. account created, confirm email).
  /// Shown as a green popup, never as a red error.
  String? get noticeMessage => _noticeMessage;
  AuthUser? get currentUser => _currentUser ?? _repository.restoredUser;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void clearNotice() {
    if (_noticeMessage != null) {
      _noticeMessage = null;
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

  /// Uploads a profile picture; on success [currentUser]
  /// carries the new avatar URL.
  Future<bool> uploadAvatar(Uint8List bytes, String extension) {
    return _run(() async {
      final url = await _repository.uploadAvatar(bytes, extension);
      final user = currentUser;
      if (user != null) {
        _currentUser = user.copyWith(avatarUrl: url);
      }
    });
  }

  /// Refreshes the avatar URL from the profile row (restored
  /// sessions may carry a stale metadata copy).
  Future<void> loadAvatarUrl() async {
    final url = await _repository.fetchAvatarUrl();
    final user = currentUser;
    if (url != null && user != null && user.avatarUrl != url) {
      _currentUser = user.copyWith(avatarUrl: url);
      notifyListeners();
    }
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
    _noticeMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on AuthFailure catch (failure) {
      if (failure.isNotice) {
        _noticeMessage = failure.message;
      } else {
        _errorMessage = failure.message;
      }
      return false;
    } catch (error) {
      _errorMessage = friendlyErrorMessage(error);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
