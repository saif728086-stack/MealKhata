import 'dart:typed_data';

/// A signed-in Mil Adda user, as the UI needs to know them.
///
/// Deliberately contains no password or token: credentials are
/// handled by the backend (Supabase Auth later) and never stored
/// in the app as plain text.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String email;

  /// Profile picture URL, when set (free premium feature).
  final String? avatarUrl;

  AuthUser copyWith({String? avatarUrl}) => AuthUser(
    id: id,
    name: name,
    email: email,
    avatarUrl: avatarUrl ?? this.avatarUrl,
  );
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

  /// Signs in with Google: native account-picker popup first,
  /// browser OAuth as fallback. Completion arrives via
  /// [authStateChanges] once the session is created.
  Future<void> signInWithGoogle();

  /// Signed-in user changes, including OAuth deep-link returns.
  Stream<AuthUser?> get authStateChanges;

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

  /// Changes password after verifying the current one.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Signs the current user out and clears the saved session.
  Future<void> signOut();

  /// Signed-in user from a restored session, or null.
  AuthUser? get restoredUser;

  /// Uploads a profile picture and returns its public URL.
  Future<String> uploadAvatar(Uint8List bytes, String extension);

  /// Current profile picture URL from the profile row, or null.
  Future<String?> fetchAvatarUrl();
}
