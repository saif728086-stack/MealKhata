import 'package:shared_preferences/shared_preferences.dart';

/// Local "last seen" markers behind the numeric badges
/// (navigation pattern 14: meaningful counts, never a bare dot).
///
/// Chat and the notification feed have no server read state, so
/// unread = items newer than the last time this phone opened
/// that screen for this mess. First sight of a mess starts the
/// marker at now, so old history never shows as a fake unread
/// pile; only genuinely new items count after that.
abstract final class UnreadCounts {
  static String _chatKey(String messId) => 'chat_last_seen_$messId';
  static String _notificationKey(String messId) =>
      'notifications_last_seen_$messId';

  static Future<DateTime?> _lastSeen(String key) async {
    try {
      // No timeout timer: badges are decoration, and a hung
      // prefs read must never leave work pending behind it.
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      return raw == null ? null : DateTime.tryParse(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _markSeen(String key, DateTime at) async {
    try {
      // No timeout timer: badges are decoration, and a hung
      // prefs read must never leave work pending behind it.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, at.toUtc().toIso8601String());
    } catch (_) {
      // Badge decoration only; never block the screen for it.
    }
  }

  /// Last time chat was opened for [messId]; null on first sight.
  static Future<DateTime?> chatLastSeen(String messId) =>
      _lastSeen(_chatKey(messId));

  static Future<void> markChatSeen(String messId, [DateTime? at]) =>
      _markSeen(_chatKey(messId), at ?? DateTime.now());

  static Future<DateTime?> notificationsLastSeen(String messId) =>
      _lastSeen(_notificationKey(messId));

  static Future<void> markNotificationsSeen(String messId, [DateTime? at]) =>
      _markSeen(_notificationKey(messId), at ?? DateTime.now());

  /// Items strictly newer than [lastSeen]. A null marker (first
  /// sight) counts nothing: the caller starts the marker then.
  static int countNewerThan(Iterable<DateTime> times, DateTime? lastSeen) {
    if (lastSeen == null) return 0;
    return times.where((t) => t.isAfter(lastSeen)).length;
  }

  /// Badge text: the real count, capped so the round badge
  /// stays compact. Chat caps at 9+ (Rayhan, 2026-12-31).
  static String badgeLabel(int count, {bool capAtNine = false}) =>
      capAtNine && count > 9
      ? '9+'
      : count > 99
      ? '99+'
      : '$count';
}
