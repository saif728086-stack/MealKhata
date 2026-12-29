import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';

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
    this.backgroundColor = AppColors.primarySoft,
    this.foregroundColor = AppColors.primaryDark,
  });

  final String name;
  final String? avatarUrl;
  final double radius;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl;
    final initial = (name.isEmpty ? 'স' : name.characters.first).toUpperCase();
    final diameter = radius * 2;
    final fallback = SizedBox(
      width: diameter,
      height: diameter,
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            color: foregroundColor,
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.78,
          ),
        ),
      ),
    );
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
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
