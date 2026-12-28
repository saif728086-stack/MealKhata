import 'package:material_ui/material_ui.dart';

/// Mil Adda brand colours.
///
/// Keep every colour used by the app in this one file so the whole
/// interface stays consistent and easy to change later.
abstract final class AppColors {
  /// Main brand orange: buttons, AppBar, highlights.
  static const Color primary = Color(0xFFF97316);

  /// Darker orange: pressed states and emphasis.
  static const Color primaryDark = Color(0xFFEA580C);

  /// Light orange: soft highlights and icon backgrounds.
  static const Color primaryLight = Color(0xFFFDBA74);

  /// Warm cream page background.
  static const Color background = Color(0xFFFFF8F2);

  /// Card and surface background.
  static const Color card = Color(0xFFFFFFFF);

  /// Main text colour.
  static const Color textPrimary = Color(0xFF292524);

  /// Solid black for amounts and primary labels (user preference).
  static const Color textBlack = Color(0xFF1C1917);

  /// Secondary / supporting text colour.
  static const Color textSecondary = Color(0xFF78716C);

  /// Positive amounts and success states.
  static const Color success = Color(0xFF16A34A);

  /// Errors and negative amounts.
  static const Color error = Color(0xFFDC2626);

  /// Very light orange wash for icon backgrounds and soft highlights.
  static const Color primarySoft = Color(0xFFFFF1E6);

  /// Very light red wash for error icon backgrounds.
  static const Color errorSoft = Color(0xFFFDECEC);

  /// Warm border colour for cards and inputs.
  static const Color border = Color(0xFFF0E2D4);
}
