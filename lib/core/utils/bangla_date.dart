/// Shared Bangla date labels with English digits.
///
/// Example: `28 ডিসেম্বর 2026`. Amounts and dates deliberately
/// use English digits; month names stay in Bangla script.
const List<String> banglaMonthNames = [
  'জানুয়ারি',
  'ফেব্রুয়ারি',
  'মার্চ',
  'এপ্রিল',
  'মে',
  'জুন',
  'জুলাই',
  'আগস্ট',
  'সেপ্টেম্বর',
  'অক্টোবর',
  'নভেম্বর',
  'ডিসেম্বর',
];

const List<String> banglaMonthShortNames = [
  'জানু',
  'ফেব্রু',
  'মার্চ',
  'এপ্রিল',
  'মে',
  'জুন',
  'জুলাই',
  'আগস্ট',
  'সেপ্টে',
  'অক্টো',
  'নভে',
  'ডিসে',
];

String banglaMonthName(DateTime date) => banglaMonthNames[date.month - 1];

String banglaMonthShortName(DateTime date) =>
    banglaMonthShortNames[date.month - 1];

/// `ডিসেম্বর 2026`
String formatBanglaMonth(DateTime date) =>
    '${banglaMonthName(date)} ${date.year}';

/// `28 ডিসেম্বর 2026`
String formatBanglaDate(DateTime date) =>
    '${date.day} ${banglaMonthName(date)} ${date.year}';

/// `28 ডিসেম্বর`
String formatBanglaDayMonth(DateTime date) =>
    '${date.day} ${banglaMonthName(date)}';

/// Formats an ISO/date string from the database. Unparseable
/// values are returned unchanged instead of crashing the screen.
String formatBanglaDateText(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed == null ? value : formatBanglaDate(parsed);
}

/// `7:30 অপরাহ্ণ`
String formatBanglaTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'পূর্বাহ্ণ' : 'অপরাহ্ণ';
  return '$hour:$minute $period';
}

/// `28 ডিসেম্বর 2026, 7:30 অপরাহ্ণ`
String formatBanglaDateTime(DateTime dateTime) {
  final local = dateTime.toLocal();
  return '${formatBanglaDate(local)}, ${formatBanglaTime(local)}';
}

/// Same as [formatBanglaDateTime] for an ISO timestamp string.
String formatBanglaDateTimeText(String value) {
  final parsed = DateTime.tryParse(value);
  return parsed == null ? value : formatBanglaDateTime(parsed);
}
