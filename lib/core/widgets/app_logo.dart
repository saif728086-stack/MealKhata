import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../constants/app_spacing.dart';

/// MealKhata logo mark: white M on a solid orange rounded square.
///
/// Temporary identity until the final logo is designed.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'মিলখাতা লোগো',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(size * 0.26),
        ),
        alignment: Alignment.center,
        child: Text(
          'M',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.52,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Logo with the Bengali app name under it, for auth screens.
class AppLogoWithTitle extends StatelessWidget {
  const AppLogoWithTitle({super.key, this.logoSize = 84});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: logoSize),
        const SizedBox(height: AppSpacing.lg),
        Text('মিলখাতা', style: Theme.of(context).textTheme.displaySmall),
      ],
    );
  }
}
