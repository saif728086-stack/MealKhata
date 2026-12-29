import '../../../core/utils/bangla_date.dart';
import 'accounts.dart';

/// Display mapping for the notification feed.
///
/// Live rows written by a foreign version of the notify trigger
/// carry a raw ISO date (`2026-12-28`) or a bare amount
/// (`৳3000.00`) as the title, the amount/date as the body, and
/// `kind` stuck at its 'notice' default while the real kind (if
/// anywhere) sits in `type`. This mapping repairs such rows for
/// display only; rows that already read properly pass through
/// unchanged. The database side is fixed by migration 00014.

const Set<String> knownNotificationKinds = {
  'meal',
  'bazar',
  'deposit',
  'expense',
  'notice',
  'join_request',
  'join_approved',
  'meal_request',
  'meal_request_decided',
  'bazar_duty',
  'permission',
  'month_closed',
  'month_started',
  'chat_message',
};

/// Short footer label for a kind, e.g. `জমা`.
String notificationKindLabel(String kind) => switch (kind) {
  'meal' => 'মিল',
  'deposit' => 'জমা',
  'bazar' => 'বাজার খরচ',
  'expense' => 'অন্যান্য খরচ',
  'join_request' => 'যোগ দেওয়ার অনুরোধ',
  'join_approved' => 'অনুমোদিত',
  'meal_request' => 'মিল রিকুয়েস্ট',
  'meal_request_decided' => 'মিল রিকুয়েস্ট',
  'bazar_duty' => 'বাজার ডিউটি',
  'permission' => 'বিশেষ অনুমতি',
  'month_closed' => 'মাস বন্ধ',
  'month_started' => 'নতুন মাস',
  _ => 'নোটিশ',
};

/// Proper Bengali title for a kind, used when the stored title
/// is a raw date/amount. Unknown kinds get a generic title.
String notificationTitleForKind(String kind) => switch (kind) {
  'meal' => '🍔🍛 মিল যুক্ত করা হয়েছে',
  'deposit' => '💰 টাকা জমা করা হয়েছে',
  'bazar' => '🛒 বাজার খরচ যুক্ত করা হয়েছে',
  'expense' => '🧾 অন্যান্য খরচ যুক্ত করা হয়েছে',
  'join_request' => '🙋 যোগ দেওয়ার অনুরোধ',
  'join_approved' => '🎉 যোগ দেওয়া অনুমোদিত হয়েছে',
  'meal_request' => '🍽️ মিল রিকুয়েস্ট',
  'meal_request_decided' => '🍽️ মিল রিকুয়েস্টের সিদ্ধান্ত হয়েছে',
  'bazar_duty' => '🛒 বাজার ডিউটি দেওয়া হয়েছে',
  'permission' => '⭐ বিশেষ অনুমতি',
  'month_closed' => '📋 মাস বন্ধ হয়েছে',
  'month_started' => '🌅 নতুন মাস শুরু হয়েছে',
  'notice' => '📢 নোটিশ',
  'chat_message' => '💬 মেস চ্যাট',
  _ => '🧾 হিসাব যোগ হয়েছে',
};

/// Emoji for a kind (Mess Manager style titles). Decided
/// meal requests get ✅/❌ from their title text.
String notificationEmojiForKind(String kind, [String title = '']) =>
    switch (kind) {
      'meal' => '🍔🍛',
      'deposit' => '💰',
      'bazar' || 'bazar_duty' => '🛒',
      'expense' => '🧾',
      'notice' => '📢',
      'join_request' => '🙋',
      'join_approved' => '🎉',
      'meal_request' => '🍽️',
      'meal_request_decided' => title.contains('বাতিল') ? '❌' : '✅',
      'permission' => '⭐',
      'month_closed' => '📋',
      'month_started' => '🌅',
      'chat_message' => '💬',
      _ => '🔔',
    };

bool _startsWithEmoji(String text) =>
    text.isNotEmpty && text.runes.first > 0x2000;

/// Title with its kind emoji in front (no double emoji).
String emojiNotificationTitle(String kind, String title) =>
    _startsWithEmoji(title)
    ? title
    : '${notificationEmojiForKind(kind, title)} $title';

/// The kind to display: `kind` when it says something real,
/// otherwise the legacy `type` column. A 'notice' kind with a
/// meaningful type means the trigger never set kind.
String effectiveNotificationKind(String? kind, String? type) {
  final k = kind?.trim().toLowerCase() ?? '';
  final t = type?.trim().toLowerCase() ?? '';
  if (knownNotificationKinds.contains(k) && k != 'notice') return k;
  if (knownNotificationKinds.contains(t) && t != 'notice') return t;
  if (knownNotificationKinds.contains(k)) return k;
  if (knownNotificationKinds.contains(t)) return t;
  return k.isNotEmpty ? k : 'notice';
}

/// Outcome of a `meal_request_decided` notification. The row
/// has no status column, so the decision is derived from its
/// text (written by `decide_meal_request`, migration 00010):
/// title `মিল রিকুয়েস্ট অনুমোদিত` / `মিল রিকুয়েস্ট বাতিল`,
/// body `... অনুমোদন হয়েছে।` / `... বাতিল হয়েছে।`.
/// The title decides first — a body can mention the other
/// outcome (e.g. approving a meal-off request) without
/// flipping the result. Unknown text stays [unknown] so the
/// feed keeps its neutral icon instead of guessing a tick.
enum MealRequestDecision { approved, rejected, unknown }

MealRequestDecision mealRequestDecisionOf(MessNotification row) =>
    mealRequestDecision(row.title, row.body);

MealRequestDecision mealRequestDecision(String title, String body) {
  bool rejected(String text) =>
      text.contains('বাতিল') || text.contains('প্রত্যাখ্যান');
  bool approved(String text) =>
      text.contains('অনুমোদিত') || text.contains('অনুমোদন');
  if (rejected(title)) return MealRequestDecision.rejected;
  if (approved(title)) return MealRequestDecision.approved;
  if (body.contains('বাতিল হয়েছে') || body.contains('প্রত্যাখ্যান')) {
    return MealRequestDecision.rejected;
  }
  if (approved(body)) return MealRequestDecision.approved;
  return MealRequestDecision.unknown;
}

final RegExp _isoDateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}([T ].*)?$');
final RegExp _amountOnly = RegExp(
  r'^[৳$]?\s*[0-9০-৯][0-9০-৯,]*(\.[0-9০-৯]+)?\s*(টাকা)?$',
);

bool _isIsoDateOnly(String value) =>
    _isoDateOnly.hasMatch(value) && DateTime.tryParse(value) != null;

bool _isAmountOnly(String value) => _amountOnly.hasMatch(value);

bool _isBadText(String value) =>
    value.isEmpty || _isIsoDateOnly(value) || _isAmountOnly(value);

String _englishDigits(String value) {
  const bangla = '০১২৩৪৫৬৭৮৯';
  var out = value;
  for (var i = 0; i < bangla.length; i++) {
    out = out.replaceAll(bangla[i], '$i');
  }
  return out;
}

/// `৳3000.00` -> `3000`, `1,250.50 টাকা` -> `1250.5`.
String? _amountText(String value) {
  if (!_isAmountOnly(value)) return null;
  final digits = _englishDigits(value).replaceAll(RegExp(r'[^0-9.]'), '');
  final amount = double.tryParse(digits);
  if (amount == null) return null;
  if (amount == amount.truncateToDouble()) {
    return amount.toInt().toString();
  }
  return amount
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String? _dateText(String value) {
  if (!_isIsoDateOnly(value)) return null;
  final parsed = DateTime.tryParse(value);
  return parsed == null ? null : formatBanglaDate(parsed);
}

/// Readable body built from whatever pieces a bad row kept.
String _composeBody(String kind, String? amount, String? date) {
  final when = date == null ? '' : ' ($date)';
  return switch (kind) {
    'meal' =>
      amount == null ? 'মিল যোগ হয়েছে$when।' : '$amount মিল যোগ হয়েছে$when।',
    'deposit' =>
      amount == null
          ? 'টাকা জমা হয়েছে$when।'
          : '$amount টাকা জমা হয়েছে$when।',
    'bazar' =>
      amount == null
          ? 'বাজার খরচ যোগ হয়েছে$when।'
          : '$amount টাকা বাজার খরচ যোগ হয়েছে$when।',
    'expense' =>
      amount == null
          ? 'অন্যান্য খরচ যোগ হয়েছে$when।'
          : '$amount টাকা অন্যান্য খরচ যোগ হয়েছে$when।',
    'bazar_duty' => 'বাজার ডিউটি দেওয়া হয়েছে$when।',
    _ =>
      amount == null
          ? 'হিসাব যোগ হয়েছে$when।'
          : '$amount টাকার হিসাব যোগ হয়েছে$when।',
  };
}

/// Repairs one notification for display. Good rows (readable
/// title and body) keep their exact text; only the effective
/// kind may change. Idempotent: normalising twice is a no-op.
MessNotification normalizeNotification(MessNotification row) {
  final kind = effectiveNotificationKind(row.kind, row.type);
  final rawTitle = row.title.trim();
  final rawBody = cleanEntryNote(row.body.trim()) ?? '';
  final titleBad = _isBadText(rawTitle);
  final bodyBad = _isBadText(rawBody);
  if (!titleBad && !bodyBad && kind == row.kind) {
    final titled = emojiNotificationTitle(kind, rawTitle);
    if (titled == row.title && rawBody == row.body) return row;
    return MessNotification(
      id: row.id,
      kind: kind,
      title: titled,
      body: rawBody,
      createdAt: row.createdAt,
      actorId: row.actorId,
      actorName: row.actorName,
      type: row.type,
    );
  }

  // Pieces the bad row still carries, from either field.
  final amount = _amountText(rawTitle) ?? _amountText(rawBody);
  final date = _dateText(rawTitle) ?? _dateText(rawBody);

  final title = emojiNotificationTitle(
    kind,
    titleBad ? notificationTitleForKind(kind) : rawTitle,
  );
  final String body;
  if (bodyBad) {
    // A good title with an empty body keeps the title as body
    // when there is no amount/date piece to compose from.
    body = (!titleBad && amount == null && date == null)
        ? rawTitle
        : _composeBody(kind, amount, date);
  } else {
    // Readable body: keep it, but do not lose a date/amount
    // that only the bad title carried.
    var text = rawBody;
    if (date != null && !text.contains(date)) {
      text = '$text ($date)';
    }
    if (amount != null &&
        kind != 'meal' &&
        !text.contains(amount) &&
        _isAmountOnly(rawTitle)) {
      text = '$text পরিমাণ: $amount টাকা।';
    }
    body = text;
  }

  return MessNotification(
    id: row.id,
    kind: kind,
    title: title,
    body: body,
    createdAt: row.createdAt,
    type: row.type,
    actorId: row.actorId,
    actorName: row.actorName,
  );
}

/// Builds a display-ready notification from a raw
/// `mess_notifications` row map. `actor_name` may be merged in
/// by the repository after a profiles lookup.
MessNotification normalizeNotificationRow(Map<String, dynamic> map) {
  return normalizeNotification(
    MessNotification(
      id: map['id']?.toString() ?? '',
      kind: (map['kind'] as String?) ?? 'notice',
      type: map['type'] as String?,
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      createdAt:
          DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
      actorId: map['actor_id'] as String?,
      actorName: map['actor_name'] as String?,
    ),
  );
}

/// Structured detail for the tap-to-open sheet, parsed from the
/// (normalised) title/body when no structured fields exist.
class NotificationDetail {
  const NotificationDetail({
    required this.kindLabel,
    required this.title,
    required this.body,
    this.who,
    this.amountLabel,
    this.amountText,
    this.dateText,
    this.note,
    this.category,
  });

  final String kindLabel;
  final String title;
  final String body;

  /// Who it is about / who did it, when known or parseable.
  final String? who;

  /// `পরিমাণ` or `মিলের পরিমাণ`.
  final String? amountLabel;
  final String? amountText;

  /// Entry date in Bangla, falling back to the row's date.
  final String? dateText;

  /// Note / বিবরণ text parsed from the body.
  final String? note;

  /// Expense category (`X খাতে ...`), when present.
  final String? category;
}

NotificationDetail parseNotificationDetail(MessNotification rawRow) {
  final row = normalizeNotification(rawRow);
  final body = row.body;

  String? who = (row.actorName?.trim().isNotEmpty ?? false)
      ? row.actorName!.trim()
      : null;
  if (who == null) {
    // 'রায়হান-এর নামে ...', 'রায়হান-এর 2 মিল ...',
    // 'রায়হান-এর বাজার: ...', 'রায়হান যোগ দিতে চান ...'
    final match =
        RegExp(r'^(.+?)-এর(?:\s|$)').firstMatch(body) ??
        RegExp(r'^(.+?)\s+যোগ দিতে').firstMatch(body);
    final name = match?.group(1)?.trim();
    if (name != null && name.isNotEmpty && name.length <= 60) {
      who = name;
    }
  }

  String? amountText;
  String? amountLabel;
  final money = RegExp(r'([0-9][0-9,]*(?:\.[0-9]+)?)\s*টাকা').firstMatch(body);
  final mealQty = RegExp(r'([0-9]+(?:\.[0-9]+)?)\s*মিল').firstMatch(body);
  if (row.kind == 'meal' && mealQty != null) {
    amountLabel = 'মিলের পরিমাণ';
    amountText = '${_trimNumber(mealQty.group(1)!)} মিল';
  } else if (money != null) {
    amountLabel = 'পরিমাণ';
    amountText = '${_trimNumber(money.group(1)!)} টাকা';
  } else if (mealQty != null) {
    amountLabel = 'মিলের পরিমাণ';
    amountText = '${_trimNumber(mealQty.group(1)!)} মিল';
  }

  String? dateText;
  final iso = RegExp(r'\d{4}-\d{2}-\d{2}').firstMatch(body);
  if (iso != null) {
    final parsed = DateTime.tryParse(iso.group(0)!);
    if (parsed != null) dateText = formatBanglaDate(parsed);
  }
  if (dateText == null) {
    // '(28 ডিসেম্বর 2026)' written by the trigger, or the
    // older '(28 Dec 2026)' shape from migration 00007.
    final bangla = RegExp(r'\((\d{1,2}\s+\S+\s+\d{4})\)').firstMatch(body);
    if (bangla != null) {
      dateText = _banglaDateFromText(bangla.group(1)!) ?? bangla.group(1);
    }
  }
  dateText ??= formatBanglaDate(row.createdAt.toLocal());

  String? note;
  final noteMatch = RegExp(r'(?:নোট|বিবরণ):\s*(.+?)\s*$').firstMatch(body);
  if (noteMatch != null) {
    note = noteMatch.group(1)?.replaceFirst(RegExp(r'।$'), '').trim();
    if (note != null && note.isEmpty) note = null;
  }

  String? category;
  if (row.kind == 'expense') {
    final match = RegExp(r'^(.+?)\s+খাতে\s').firstMatch(body);
    final value = match?.group(1)?.trim();
    if (value != null && value.isNotEmpty && value.length <= 60) {
      category = value;
    }
  }

  return NotificationDetail(
    kindLabel: notificationKindLabel(row.kind),
    title: row.title,
    body: body,
    who: who,
    amountLabel: amountLabel,
    amountText: amountText,
    dateText: dateText,
    note: note,
    category: category,
  );
}

String _trimNumber(String value) {
  final parsed = double.tryParse(value.replaceAll(',', ''));
  if (parsed == null) return value;
  if (parsed == parsed.truncateToDouble()) {
    return parsed.toInt().toString();
  }
  return parsed
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// `28 Dec 2026` -> `28 ডিসেম্বর 2026`; already-Bangla text is
/// returned as-is, anything else null.
String? _banglaDateFromText(String value) {
  const months = {
    'Jan': 1,
    'Feb': 2,
    'Mar': 3,
    'Apr': 4,
    'May': 5,
    'Jun': 6,
    'Jul': 7,
    'Aug': 8,
    'Sep': 9,
    'Oct': 10,
    'Nov': 11,
    'Dec': 12,
  };
  final match = RegExp(r'^(\d{1,2})\s+([A-Za-z]{3})[a-z]*\s+(\d{4})$')
      .firstMatch(value.trim());
  if (match == null) {
    return banglaMonthNames.any(value.contains) ? value : null;
  }
  final month = months[match.group(2)];
  if (month == null) return null;
  return formatBanglaDate(
    DateTime(int.parse(match.group(3)!), month, int.parse(match.group(1)!)),
  );
}
