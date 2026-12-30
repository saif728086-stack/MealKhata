import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../../../core/avatar_validation.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/network_error.dart';
import '../../../core/push_notifications.dart';
import '../domain/auth_repository.dart';

/// Supabase Auth implementation.
///
/// When no project is configured yet (see [SupabaseConfig]), every
/// call fails honestly with a Bengali "not available yet" message
/// instead of simulating success. Passwords go only to Supabase
/// Auth over HTTPS and are never stored in the app.
class SupabaseAuthRepository implements AuthRepository {
  const SupabaseAuthRepository();

  static const String pendingMessage = 'লগইন করা যাচ্ছে না। আবার চেষ্টা করুন।';

  SupabaseClient get _client {
    if (!SupabaseConfig.isConfigured) {
      throw const AuthFailure(pendingMessage);
    }
    return Supabase.instance.client;
  }

  @override
  AuthUser? get restoredUser {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      final user = Supabase.instance.client.auth.currentUser;
      return user == null ? null : _toAuthUser(user);
    } catch (_) {
      return null;
    }
  }

  AuthUser _toAuthUser(User user) {
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final name =
        metadata['full_name'] as String? ?? metadata['name'] as String? ?? '';
    return AuthUser(
      id: user.id,
      name: name,
      email: user.email ?? '',
      avatarUrl:
          metadata['avatar_url'] as String? ?? metadata['picture'] as String?,
    );
  }

  AuthFailure _mapError(AuthException error) {
    if (isNetworkError(error)) {
      return const AuthFailure(networkErrorMessage);
    }
    final message = error.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return const AuthFailure('ইমেইল বা পাসওয়ার্ড ভুল। আবার চেষ্টা করুন।');
    }
    if (message.contains('already registered') ||
        message.contains('already exists')) {
      return const AuthFailure(
        'এই ইমেইল দিয়ে আগেই অ্যাকাউন্ট আছে। লগইন করুন।',
      );
    }
    if (message.contains('email not confirmed')) {
      return const AuthFailure(
        'ইমেইল confirm করা হয়নি। ইমেইলের link-এ tap করুন।',
      );
    }
    if (message.contains('weak') ||
        message.contains('at least') ||
        message.contains('too short')) {
      return const AuthFailure('পাসওয়ার্ড কমপক্ষে 8 অক্ষরের হতে হবে।');
    }
    if (message.contains('rate limit') || message.contains('too many')) {
      return const AuthFailure(
        'অনেকবার চেষ্টা হয়েছে। একটু পরে আবার চেষ্টা করুন।',
      );
    }
    return const AuthFailure('কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।');
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('লগইন হয়নি। আবার চেষ্টা করুন।');
      }
      return _toAuthUser(user);
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw AuthFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Stream<AuthUser?> get authStateChanges {
    if (!SupabaseConfig.isConfigured) return const Stream.empty();
    return Supabase.instance.client.auth.onAuthStateChange.map((state) {
      final user = state.session?.user;
      if (user != null) {
        // Google profile pic becomes the app avatar directly
        // (browser flow lands here; native syncs below too).
        final metadata = user.userMetadata ?? const <String, dynamic>{};
        final picture =
            metadata['picture'] as String? ?? metadata['avatar_url'] as String?;
        if (picture != null && picture.contains('googleusercontent')) {
          _syncGoogleAvatar(user.id, picture);
        }
      }
      return user == null ? null : _toAuthUser(user);
    });
  }

  static String? _syncedGoogleAvatar;

  /// Writes the Google picture to profiles.avatar_url so
  /// member lists and chat show it everywhere. A custom
  /// uploaded picture is never overwritten.
  void _syncGoogleAvatar(String userId, String picture) {
    final marker = '$userId|$picture';
    if (_syncedGoogleAvatar == marker) return;
    _syncedGoogleAvatar = marker;
    () async {
      try {
        final row = await _client
            .from('profiles')
            .select('avatar_url')
            .eq('id', userId)
            .maybeSingle();
        final current = row?['avatar_url'] as String?;
        if (current != null &&
            current.isNotEmpty &&
            !current.contains('googleusercontent')) {
          return;
        }
        if (current == picture) return;
        await _client.from('profiles').upsert({
          'id': userId,
          'avatar_url': picture,
        });
      } catch (_) {
        _syncedGoogleAvatar = null;
      }
    }();
  }

  /// One-time native Google Sign-In setup. The web client ID is
  /// the audience of the ID token Supabase verifies; the Android
  /// OAuth client (package + signing SHA-1) is matched by Google
  /// itself, so no Android client ID is passed here.
  static Future<void>? _googleInit;

  Future<void> _initGoogle() {
    return _googleInit ??= GoogleSignIn.instance
        .initialize(serverClientId: SupabaseConfig.googleWebClientId)
        .catchError((Object error) {
          // Allow a retry next time instead of caching failure.
          _googleInit = null;
          throw error;
        });
  }

  @override
  Future<void> signInWithGoogle() async {
    if (SupabaseConfig.googleWebClientId.isEmpty) {
      throw const AuthFailure('Google login এখনো চালু হয়নি।');
    }
    // Native account-picker popup first, like other apps. The
    // session arrives through authStateChanges, same as the
    // browser flow, so screens need no separate handling.
    try {
      await _initGoogle();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure('Google login হয়নি। আবার চেষ্টা করুন।');
      }
      await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      final user = _client.auth.currentUser;
      final photo = account.photoUrl;
      if (user != null && photo != null && photo.isNotEmpty) {
        _syncGoogleAvatar(user.id, photo);
      }
      return;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        // The user backed out of the picker; do not shove the
        // browser flow at them.
        throw const AuthFailure('Google login বাতিল হয়েছে।');
      }
      // Native unavailable/misconfigured on this phone: fall
      // through to the browser flow below.
    } catch (_) {
      // Any other native failure (including Supabase rejecting
      // the ID token) also falls back to the browser flow.
    }
    try {
      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: SupabaseConfig.authCallbackUrl,
      );
      if (!launched) {
        throw const AuthFailure('Google login খোলা যায়নি। আবার চেষ্টা করুন।');
      }
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw AuthFailure(
        friendlyErrorMessage(
          error,
          fallback: 'Google login হয়নি। আবার চেষ্টা করুন।',
        ),
      );
    }
  }

  @override
  Future<AuthUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': name},
        emailRedirectTo: SupabaseConfig.authCallbackUrl,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('অ্যাকাউন্ট তৈরি হয়নি। আবার চেষ্টা করুন।');
      }
      if (response.session == null) {
        throw const AuthFailure(
          'অ্যাকাউন্ট তৈরি হয়েছে। ইমেইলের link-এ tap করে confirm করে লগইন করুন।',
          isNotice: true,
        );
      }
      return _toAuthUser(user);
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw AuthFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email,
        redirectTo: SupabaseConfig.authCallbackUrl,
      );
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw AuthFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final user = _client.auth.currentUser;
      final email = user?.email;
      if (user == null || email == null || email.isEmpty) {
        throw const AuthFailure('আগে লগইন করুন।');
      }
      // Verify current password by re-authenticating; a wrong
      // one fails here and the password stays unchanged.
      try {
        await _client.auth.signInWithPassword(
          email: email,
          password: currentPassword,
        );
      } on AuthException catch (error) {
        if (isNetworkError(error)) {
          throw const AuthFailure(networkErrorMessage);
        }
        throw const AuthFailure('বর্তমান পাসওয়ার্ড ভুল। আবার চেষ্টা করুন।');
      }
      await _client.auth.updateUser(UserAttributes(password: newPassword));
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapError(error);
    } catch (error) {
      throw AuthFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<String> uploadAvatar(Uint8List bytes, String extension) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        throw const AuthFailure('আগে লগইন করুন।');
      }
      final problem = AvatarValidation.validate(
        byteCount: bytes.length,
        extension: extension,
      );
      if (problem != null) throw AuthFailure(problem);
      final ext = extension.toLowerCase().replaceAll('.', '');
      final path = '${user.id}/avatar.$ext';
      await _client.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      // Cache-buster so the new picture shows immediately.
      final url =
          '${_client.storage.from('avatars').getPublicUrl(path)}'
          '?v=${DateTime.now().millisecondsSinceEpoch}';
      await _client
          .from('profiles')
          .update({'avatar_url': url})
          .eq('id', user.id);
      await _client.auth.updateUser(UserAttributes(data: {'avatar_url': url}));
      return url;
    } on AuthFailure {
      rethrow;
    } on StorageException catch (error) {
      throw AuthFailure(
        friendlyErrorMessage(
          error,
          fallback: 'ছবি upload হয়নি। আবার চেষ্টা করুন।',
        ),
      );
    } catch (error) {
      throw AuthFailure(friendlyErrorMessage(error));
    }
  }

  @override
  Future<String?> fetchAvatarUrl() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return null;
      final row = await _client
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      return row?['avatar_url'] as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signOut() async {
    if (!SupabaseConfig.isConfigured) {
      return;
    }
    // Clear this device's push token while still signed in
    // (RLS needs the session); after logout no notification
    // for this account may reach this phone.
    await PushNotifications.clearTokenOnLogout();
    await _client.auth.signOut();
    // Best effort: clear the native Google session too, so the
    // next Google login shows the account picker again instead
    // of silently reusing the same account.
    try {
      await _initGoogle();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
