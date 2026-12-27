import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../mess/presentation/mess_action_button.dart';
import '../../mess/presentation/mess_card.dart';
import '../../mess/presentation/mess_controller.dart';
import '../../mess/presentation/mess_error_banner.dart';

/// Dashboard: welcome plus the user's real messes.
///
/// Loads the signed-in user's messes from the backend and shows
/// them right away; the empty state appears only when the user
/// truly has no mess. No figures are invented here.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.authController,
    required this.messController,
  });

  final AuthController authController;
  final MessController messController;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.messController.loadMyMesses();
    });
  }

  Future<void> _logout() async {
    await widget.authController.signOut();
    if (mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.welcome, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConstants.appNameBn),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'লগআউট',
            onPressed: _logout,
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.messController,
          builder: (context, _) {
            final controller = widget.messController;
            return ListView(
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
                if (controller.isLoadingMesses)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
                    child: AppLoadingIndicator(),
                  )
                else if (controller.myMesses.isEmpty)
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
                    ),
                  )
                else
                  for (final mess in controller.myMesses) ...[
                    MessCard(mess: mess),
                    const SizedBox(height: AppSpacing.md),
                  ],
                if (controller.errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  MessErrorBanner(message: controller.errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                  AppSecondaryButton(
                    label: 'আবার চেষ্টা করুন',
                    icon: Icons.refresh,
                    onPressed: controller.loadMyMesses,
                  ),
                ],
                const SizedBox(height: AppSpacing.xxl),
                MessActionButton(controller: controller),
              ],
            );
          },
        ),
      ),
    );
  }
}
