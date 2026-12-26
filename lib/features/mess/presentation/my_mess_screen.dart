import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import 'mess_controller.dart';
import 'mess_error_banner.dart';

/// আমার মেস: messes the user belongs to, plus create/join actions.
///
/// Shows a loading state while fetching, the empty state when the
/// user has no mess yet, and an error banner with retry on failure.
/// No mess data is ever invented here.
class MyMessScreen extends StatefulWidget {
  const MyMessScreen({super.key, required this.controller});

  final MessController controller;

  @override
  State<MyMessScreen> createState() => _MyMessScreenState();
}

class _MyMessScreenState extends State<MyMessScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.loadMyMesses();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('আমার মেস')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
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
                          'নিজের মেস তৈরি করুন, অথবা মেস কোড দিয়ে '
                          'আগের কোনো মেসে যোগ দিন।',
                    ),
                  )
                else
                  for (final mess in controller.myMesses) ...[
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(mess.name, style: textTheme.titleMedium),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'আপনার ভূমিকা: ${mess.myRole?.labelBn ?? 'সদস্য'}',
                            style: textTheme.bodyMedium,
                          ),
                          if (mess.code != null) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'মেস কোড: ${mess.code}',
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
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
            );
          },
        ),
      ),
    );
  }
}
