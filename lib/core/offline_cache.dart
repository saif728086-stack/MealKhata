import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Last-seen data cache so the app still shows real figures
/// offline instead of blank screens or invented numbers.
///
/// Only data the server already returned is stored, as JSON in
/// SharedPreferences. When a load fails and a cache entry exists,
/// controllers fall back to it and the UI shows an offline banner.
/// No cache = no fallback; the normal error shows.
abstract final class OfflineCache {
  static const String _prefix = 'offline_cache_';

  static Future<void> save(String key, Object? json) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$key', jsonEncode(json));
    } catch (_) {
      // Cache is best-effort; failing to store must not break saves.
    }
  }

  static Future<Object?> read(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      final raw = prefs.getString('$_prefix$key');
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      await prefs.remove('$_prefix$key');
    } catch (_) {
      // Nothing else to do.
    }
  }
}
