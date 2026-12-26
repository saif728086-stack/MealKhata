import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/app_card.dart';

/// Foundation dashboard screen.
///
/// This is only the starting screen of the project. Real mess data
/// (members, meals, bazar, deposits) will be added in later phases,
/// so nothing here pretends to be a real account figure.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text(AppConstants.appNameBn)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('মিলখাতায় স্বাগতম', style: textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'মেসের সদস্য, প্রতিদিনের মিল, বাজার খরচ আর জমা টাকার '
              'হিসাব সহজে রাখার অ্যাপ।',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.restaurant_menu,
                      color: AppColors.primaryDark,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('ড্যাশবোর্ড', style: textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    'মেস তৈরি করার পর এখানে মাসের হিসাবের '
                    'সারসংক্ষেপ দেখা যাবে।',
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
