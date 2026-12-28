import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local error tracking: uncaught errors are logged on-device
/// (last 20, SharedPreferences) so problems can be inspected
/// later instead of vanishing.
///
/// TODO(sentry): when Rayhan approves a Sentry account/project,
/// forward [record] to Sentry.captureException with the DSN from
/// build config. No DSN or account exists yet — do not add one
/// without his approval.
abstract final class ErrorLog {
  static const String _key = 'error_log';
  static const int _maxEntries = 20;

  static Future<void> record(Object error, StackTrace? stack) async {
    debugPrint('MilAdda error: $error');
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      final entries = prefs.getStringList(_key) ?? [];
      entries.add(
        jsonEncode({
          'at': DateTime.now().toIso8601String(),
          'error': error.toString(),
          'stack': stack?.toString().split('\n').take(12).join('\n'),
        }),
      );
      while (entries.length > _maxEntries) {
        entries.removeAt(0);
      }
      await prefs.setStringList(_key, entries);
    } catch (_) {
      // Logging must never crash the app.
    }
  }

  static Future<List<String>> read() async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 300),
      );
      return prefs.getStringList(_key) ?? [];
    } catch (_) {
      return [];
    }
  }
}
