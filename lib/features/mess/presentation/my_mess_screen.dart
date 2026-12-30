import 'package:material_ui/material_ui.dart';

import '../../../core/live_refresh.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import 'mess_action_button.dart';
import 'mess_card.dart';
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
  final _live = LiveRefresher();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.loadMyMesses();
    });
    // Join approval appears without re-entering.
    _live.start(() => widget.controller.loadMyMesses(claim: false));
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('আমার মেস')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return ListView(
              key: const PageStorageKey('my-mess'),
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
                if (!controller.hasLoadedMesses ||
                    (controller.isLoadingMesses &&
                        controller.myMesses.isEmpty &&
                        controller.pendingRequest == null))
                  const ListSkeleton(count: 3)
                else if (controller.myMesses.isEmpty &&
                    controller.errorMessage != null)
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.xxxl,
                    ),
                    child: ErrorState(
                      title: 'ইন্টারনেট সংযোগ নেই',
                      message: controller.errorMessage!,
                      onRetry: controller.loadMyMesses,
                      secondaryLabel: 'সর্বশেষ ডিটেইলস',
                      onSecondary: () async {
                        final shown = await controller.showLastCachedDetails();
                        if (!context.mounted) return;
                        if (!shown) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('আগের কোনো তথ্য সংরক্ষিত নেই'),
                            ),
                          );
                        }
                      },
                    ),
                  )
                else if (controller.myMesses.isEmpty &&
                    controller.pendingRequest != null)
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: AppColors.primarySoft,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.hourglass_top_rounded,
                            size: 30,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'আপনি ইতিমধ্যে একটি মেসে যোগ দেওয়ার '
                          'অনুরোধ করেছেন',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            controller.pendingRequest!.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'ম্যানেজারের অনুমোদনের অপেক্ষায়',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textBlack,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),
                        AppSecondaryButton(
                          label: 'অনুরোধ বাতিল করুন',
                          icon: Icons.close,
                          onPressed: () async {
                            final yes = await showConfirmDialog(
                              context,
                              icon: Icons.close_rounded,
                              iconColor: AppColors.error,
                              iconBackground: AppColors.errorSoft,
                              title: 'অনুরোধ বাতিল করবেন?',
                              detail: controller.pendingRequest!.name,
                              warning: 'যোগ দেওয়ার অনুরোধ বাতিল হয়ে যাবে।',
                              confirmLabel: 'বাতিল করুন',
                              confirmColor: AppColors.error,
                            );
                            if (!yes) return;
                            await controller.cancelJoinRequest();
                            await controller.loadMyMesses();
                          },
                        ),
                      ],
                    ),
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
                    MessCard(mess: mess),
                    const SizedBox(height: AppSpacing.md),
                  ],
                if (controller.errorMessage != null &&
                    controller.myMesses.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  MessErrorBanner(message: controller.errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                  AppSecondaryButton(
                    label: 'আবার চেষ্টা করুন',
                    icon: Icons.refresh,
                    onPressed: controller.loadMyMesses,
                  ),
                ],
                // While a join request is pending, creating or
                // joining another mess is blocked server-side,
                // so the button is hidden.
                if (controller.pendingRequest == null &&
                    controller.errorMessage == null) ...[
                  const SizedBox(height: AppSpacing.xxl),
                  MessActionButton(controller: controller),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
