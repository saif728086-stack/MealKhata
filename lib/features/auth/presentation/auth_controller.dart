import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/network_error.dart';
import '../../../core/retry.dart';
import '../domain/auth_repository.dart';

/// State layer for authentication screens.
///
/// Screens call these methods; the controller owns loading and
/// error state and talks to the injected [AuthRepository].
/// Duplicate submissions while a request is running are ignored.
class AuthController extends ChangeNotifier {
  AuthController(this._repository) {
    _hadUser = _repository.restoredUser != null;
    _authStateSubscription = _repository.authStateChanges.listen(
      (user) {
        // OAuth returns through a deep link after the browser
        // closes, outside the button's Future. Publish that user
        // here so login/register screens can navigate onwards.
        if (user != null) {
          _hadUser = true;
          _sessionExpired = false;
          _currentUser = user;
          _errorMessage = null;
          _noticeMessage = null;
          notifyListeners();
        } else if (_hadUser && !_signingOut) {
          // Session died under a signed-in user (refresh token
          // expired/revoked, signed out on another phone).
          // Without this the app stayed on the dashboard and
          // every request failed with a generic error forever;
          // the root widget now sends the user back to login.
          _hadUser = false;
          _currentUser = null;
          _sessionExpired = true;
          _errorMessage = sessionExpiredMessage;
          notifyListeners();
        }
      },
      onError: (Object error) {
        _errorMessage = error is AuthFailure
            ? error.message
            : 'Google login হয়নি। আবার চেষ্টা করুন।';
        notifyListeners();
      },
    );
  }

  final AuthRepository _repository;
  late final StreamSubscription<AuthUser?> _authStateSubscription;

  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _errorMessage;
  String? _noticeMessage;
  AuthUser? _currentUser;
  bool _hadUser = false;
  bool _signingOut = false;
  bool _sessionExpired = false;

  /// True once a live session ends without the user tapping
  /// logout. The root widget consumes it to return to login.
  bool get sessionExpired => _sessionExpired;

  void consumeSessionExpired() => _sessionExpired = false;

  bool get isLoading => _isLoading;
  bool get isGoogleLoading => _isGoogleLoading;
  String? get errorMessage => _errorMessage;

  /// Good-news message (e.g. account created, confirm email).
  /// Shown as a green popup, never as a red error.
  String? get noticeMessage => _noticeMessage;
  AuthUser? get currentUser =>
      _sessionExpired ? null : (_currentUser ?? _repository.restoredUser);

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

  /// Opens Google OAuth; success is delivered through
  /// [currentUser] when the deep-link callback creates a session.
  Future<bool> signInWithGoogle() async {
    if (_isLoading) return false;
    _isGoogleLoading = true;
    try {
      return await _run(_repository.signInWithGoogle);
    } finally {
      _isGoogleLoading = false;
      notifyListeners();
    }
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

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return _run(
      () => _repository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      ),
    );
  }

  Future<bool> sendPasswordReset({required String email}) {
    return _run(() => _repository.sendPasswordReset(email: email.trim()));
  }

  /// Uploads a profile picture; on success [currentUser]
  /// carries the new avatar URL.
  Future<bool> uploadAvatar(Uint8List bytes, String extension) {
    // A 5MB photo on a slow connection needs more than the
    // normal write budget.
    return _run(() async {
      final url = await _repository.uploadAvatar(bytes, extension);
      final user = currentUser;
      if (user != null) {
        _currentUser = user.copyWith(avatarUrl: url);
      }
    }, timeout: const Duration(seconds: 60));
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

  Future<bool> signOut() async {
    _signingOut = true;
    try {
      return await _run(() async {
        await _repository.signOut();
        _currentUser = null;
        _hadUser = false;
      });
    } finally {
      _signingOut = false;
    }
  }

  @override
  void dispose() {
    unawaited(_authStateSubscription.cancel());
    super.dispose();
  }

  Future<bool> _run(
    Future<void> Function() action, {
    Duration timeout = writeTimeout,
  }) async {
    if (_isLoading) {
      return false;
    }
    _isLoading = true;
    _errorMessage = null;
    _noticeMessage = null;
    notifyListeners();
    try {
      await action().timeout(timeout);
      return true;
    } on TimeoutException {
      _errorMessage = 'নেট ধীর, হচ্ছে না। নেট ঠিক করে আবার চেষ্টা করুন।';
      return false;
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
