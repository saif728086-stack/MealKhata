/// A signed-in Mil Adda user, as the UI needs to know them.
///
/// Deliberately contains no password or token: credentials are
/// handled by the backend (Supabase Auth later) and never stored
/// in the app as plain text.
class AuthUser {
  const AuthUser({required this.id, required this.name, required this.email});

  final String id;
  final String name;
  final String email;
}

/// A user-facing authentication failure with a Bengali message
/// that is safe to show on screen.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.isNotice = false});

  final String message;

  /// True when this is good news, not an error — e.g. the account
  /// was created and only email confirmation is left. Screens show
  /// notices as a green popup, never as a red error banner.
  final bool isNotice;

  @override
  String toString() => 'AuthFailure: $message';
}

/// Authentication operations the app depends on.
///
/// The UI and state layers only talk to this interface, so the
/// real Supabase implementation can replace the current pending
/// implementation later without touching any screen.
abstract interface class AuthRepository {
  /// Signs in with email and password.
  ///
  /// Throws [AuthFailure] with a Bengali message on failure.
  Future<AuthUser> signIn({required String email, required String password});

  /// Creates a new account.
  ///
  /// Throws [AuthFailure] with a Bengali message on failure.
  Future<AuthUser> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// Sends a password-reset link to [email].
  ///
  /// Throws [AuthFailure] with a Bengali message on failure.
  Future<void> sendPasswordReset({required String email});

  /// Signs the current user out and clears the saved session.
  Future<void> signOut();

  /// Signed-in user from a restored session, or null.
  AuthUser? get restoredUser;
}
