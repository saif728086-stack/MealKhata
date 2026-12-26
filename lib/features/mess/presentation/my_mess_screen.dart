import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';

/// আমার মেস: entry point for creating or joining a mess.
///
/// No mess data exists yet (no backend), so this shows the empty
/// state with both actions instead of any invented mess list.
class MyMessScreen extends StatelessWidget {
  const MyMessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('আমার মেস')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          children: [
            const AppCard(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.xxxl,
              ),
              child: EmptyState(
                icon: Icons.home_outlined,
                title: 'এখনো কোনো মেস তৈরি করা হয়নি',
                message:
                    'নিজের মেস তৈরি করুন, অথবা মেস কোড দিয়ে '
                    'আগের কোনো মেসে যোগ দিন।',
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            AppPrimaryButton(
              label: 'মেস তৈরি করুন',
              icon: Icons.add_home_outlined,
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.createMess),
            ),
            const SizedBox(height: AppSpacing.md),
            AppSecondaryButton(
              label: 'মেসে যোগ দিন',
              icon: Icons.group_add_outlined,
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.joinMess),
            ),
          ],
        ),
      ),
    );
  }
}
