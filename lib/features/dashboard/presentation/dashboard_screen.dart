import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';

/// Dashboard foundation screen.
///
/// No mess exists yet and there is no authentication or database
/// at this stage, so the screen shows a clean empty state instead
/// of any invented figures.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text(AppConstants.appNameBn)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          children: [
            Text('মিল আড্ডায় স্বাগতম', style: textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'মেসের সদস্য, প্রতিদিনের মিল, বাজার খরচ আর জমা টাকার '
              'হিসাব এক জায়গায় সহজে রাখুন।',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xxxl),
            const SectionHeading(title: 'আমার মেস'),
            const SizedBox(height: AppSpacing.lg),
            const AppCard(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.xxxl,
              ),
              child: EmptyState(
                icon: Icons.home_outlined,
                title: 'এখনো কোনো মেস তৈরি করা হয়নি',
                message:
                    'মেস তৈরি করলেই এখানে সদস্য, মিল আর মাসের '
                    'হিসাবের সারসংক্ষেপ দেখা যাবে।',
                action: AppPrimaryButton(
                  label: 'মেস তৈরি করুন',
                  icon: Icons.add,
                  // Mess creation arrives in a later step; the button
                  // stays disabled so nothing pretends to work yet.
                  onPressed: null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
