import 'dart:async';
import 'dart:typed_data';

import '../domain/auth_repository.dart';

/// Fake authentication for automated tests and UI preview ONLY.
///
/// This is not real authentication: it checks nothing against a
/// server, creates no account, and deliberately does not store
/// the name, email or password it receives. It must never be
/// used as the app's real repository.
class MockAuthRepository implements AuthRepository {
  MockAuthRepository({this.delay = Duration.zero, this.failure});

  /// Simulated network delay, useful for loading-state tests.
  final Duration delay;

  /// When set, every call throws this failure (error-state tests).
  final AuthFailure? failure;

  Future<void> _simulate() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final currentFailure = failure;
    if (currentFailure != null) {
      throw currentFailure;
    }
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    await _simulate();
    // Password is intentionally ignored and never stored.
    return const AuthUser(
      id: 'mock-user',
      name: 'পরীক্ষামূলক ব্যবহারকারী',
      email: 'mock@example.com',
    );
  }

  final _authStateController = StreamController<AuthUser?>.broadcast();
  int googleSignInCalls = 0;

  @override
  Stream<AuthUser?> get authStateChanges => _authStateController.stream;

  @override
  Future<void> signInWithGoogle() async {
    await _simulate();
    googleSignInCalls++;
    _authStateController.add(
      const AuthUser(
        id: 'mock-google-user',
        name: 'Google ব্যবহারকারী',
        email: 'google@example.com',
      ),
    );
  }

  @override
  Future<AuthUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await _simulate();
    return const AuthUser(
      id: 'mock-user',
      name: 'পরীক্ষামূলক ব্যবহারকারী',
      email: 'mock@example.com',
    );
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    await _simulate();
  }

  int passwordChanges = 0;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _simulate();
    if (currentPassword.isEmpty) {
      throw const AuthFailure('বর্তমান পাসওয়ার্ড ভুল।');
    }
    passwordChanges++;
  }

  @override
  Future<void> signOut() => _simulate();

  String? avatarUrl;
  int avatarUploads = 0;

  @override
  Future<String> uploadAvatar(Uint8List bytes, String extension) async {
    await _simulate();
    avatarUploads++;
    avatarUrl = 'mock://avatar.$extension';
    return avatarUrl!;
  }

  @override
  Future<String?> fetchAvatarUrl() async => avatarUrl;

  @override
  AuthUser? get restoredUser => null;
}
