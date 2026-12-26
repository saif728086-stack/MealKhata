import '../domain/auth_repository.dart';

/// Placeholder for the future Supabase Auth implementation.
///
/// Real authentication is NOT wired up yet: no Supabase project,
/// URL or anon key is configured, so every call fails honestly
/// with a Bengali "not available yet" message instead of
/// pretending to succeed. See docs/supabase-auth.md for what
/// the real integration needs.
///
/// When Supabase is configured, this class will use the Supabase
/// client (anon key only, passed with --dart-define; never a
/// service-role key) and map Supabase errors to [AuthFailure].
class SupabaseAuthRepository implements AuthRepository {
  const SupabaseAuthRepository();

  static const String _notReadyMessage =
      'লগইন সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।';

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    throw const AuthFailure(_notReadyMessage);
  }

  @override
  Future<AuthUser> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    throw const AuthFailure(_notReadyMessage);
  }

  @override
  Future<void> sendPasswordReset({required String email}) async {
    throw const AuthFailure(_notReadyMessage);
  }
}
