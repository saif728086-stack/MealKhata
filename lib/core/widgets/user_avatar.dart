import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';

/// Round profile picture with initial-letter fallback.
///
/// Shows the member's uploaded picture when [avatarUrl] is set,
/// otherwise the first letter of [name] on the soft orange disc
/// used across the app.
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
    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      backgroundImage: (url == null || url.isEmpty) ? null : NetworkImage(url),
      onBackgroundImageError: (url == null || url.isEmpty) ? null : (_, _) {},
      child: (url == null || url.isEmpty)
          ? Text(
              initial,
              style: TextStyle(
                color: foregroundColor,
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.78,
              ),
            )
          : null,
    );
  }
}
