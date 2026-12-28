/// Shared amount/quantity formatting with English digits.
///
/// Decimals show only when needed: the value is rounded to two
/// decimal places first, then trailing zeros (and a bare dot) are
/// trimmed. `3000.00` -> `3000`, `2.50` -> `2.5`, `2897.22` stays
/// `2897.22`, `0` -> `0`. Use this everywhere an amount or meal
/// quantity is shown (UI, PDF, copy/export text, notifications)
/// instead of `toStringAsFixed(2)` at the call site.
String formatAmount(num value) {
  var text = value.toStringAsFixed(2);
  if (text.contains('.')) {
    text = text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  // A tiny negative that rounds to zero must not show as `-0`.
  return text == '-0' ? '0' : text;
}
