import 'package:shared_preferences/shared_preferences.dart';

/// Invite code from a miladda://join/CODE link that still needs
/// to be joined.
///
/// The code is kept in memory and in SharedPreferences, so it
/// survives login, registration and the email-confirm round trip:
/// after a successful login the app continues to the join screen
/// with this code instead of losing it.
abstract final class PendingInvite {
  static const String _key = 'pending_invite_code';

  static String? _code;

  /// The pending code, if one was saved this session.
  static String? get code => _code;

  static String? _normalize(String? value) {
    final code = value?.trim().toUpperCase() ?? '';
    return code.isEmpty ? null : code;
  }

  /// Remember [value] as the code to join after login.
  static Future<void> save(String value) async {
    _code = _normalize(value);
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      if (_code == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setString(_key, _code!);
      }
    } catch (_) {
      // In-memory copy still works for this session.
    }
  }

  /// Load the saved code (memory first, then storage).
  static Future<String?> load() async {
    if (_code != null) return _code;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      _code = _normalize(prefs.getString(_key));
    } catch (_) {
      // Storage unavailable; treat as no pending invite.
    }
    return _code;
  }

  /// Forget the pending code (after a successful join).
  static Future<void> clear() async {
    _code = null;
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.remove(_key);
    } catch (_) {
      // Nothing else to do; memory is already cleared.
    }
  }

  /// Route to open after login: the join screen with the pending
  /// code, or [fallback] when there is no pending invite.
  static Future<String> routeAfterLogin(String fallback) async {
    final code = await load();
    return code == null ? fallback : '/join/$code';
  }
}
