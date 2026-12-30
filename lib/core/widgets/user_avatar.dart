import 'package:material_ui/material_ui.dart';

/// Round profile picture with initial-letter fallback.
///
/// Shows the member's uploaded picture when [avatarUrl] is set
/// and loads; while it is loading, or if it fails (offline,
/// dead link), the first letter of [name] shows on the soft
/// orange disc instead of a blank disc.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.avatarUrl,
    this.radius = 22,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String name;
  final String? avatarUrl;
  final double radius;

  /// Null = derive a distinct colour pair from the name, so
  /// every member reads differently at a glance (Mess Manager
  /// style); a photo always wins over the coloured initial.
  final Color? backgroundColor;
  final Color? foregroundColor;

  static const List<(Color, Color)> _palette = [
    (Color(0xFFFFEDD5), Color(0xFFEA580C)),
    (Color(0xFFDCFCE7), Color(0xFF15803D)),
    (Color(0xFFDBEAFE), Color(0xFF1D4ED8)),
    (Color(0xFFFCE7F3), Color(0xFFBE185D)),
    (Color(0xFFEDE9FE), Color(0xFF6D28D9)),
    (Color(0xFFCCFBF1), Color(0xFF0F766E)),
    (Color(0xFFFEF9C3), Color(0xFFA16207)),
    (Color(0xFFFEE2E2), Color(0xFFB91C1C)),
    (Color(0xFFE0F2FE), Color(0xFF0369A1)),
    (Color(0xFFECFCCB), Color(0xFF4D7C0F)),
  ];

  static (Color, Color) colorsFor(String name) {
    final hash = name.trim().toLowerCase().codeUnits.fold(
      0,
      (a, b) => (a * 31 + b) & 0x7fffffff,
    );
    return _palette[hash % _palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl;
    final initial = (name.isEmpty ? 'স' : name.characters.first).toUpperCase();
    final (derivedBg, derivedFg) = colorsFor(name);
    final bg = backgroundColor ?? derivedBg;
    final fg = foregroundColor ?? derivedFg;
    final diameter = radius * 2;
    final fallback = SizedBox(
      width: diameter,
      height: diameter,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: fg,
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.78,
          ),
        ),
      ),
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      child: (url == null || url.isEmpty)
          ? fallback
          : ClipOval(
              child: Image.network(
                url,
                width: diameter,
                height: diameter,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => fallback,
                loadingBuilder: (context, child, loadingProgress) =>
                    loadingProgress == null ? child : fallback,
              ),
            ),
    );
  }
}
