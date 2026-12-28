import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/mess.dart';
import 'mess_controller.dart';
import 'mess_error_banner.dart';

/// Mess details: name, role, invite code and the member list.
///
/// Accounts (meal, bazar, deposit) arrive in later steps; nothing
/// is invented here.
class MessDetailsScreen extends StatefulWidget {
  const MessDetailsScreen({
    super.key,
    required this.controller,
    required this.mess,
  });

  final MessController controller;
  final Mess mess;

  @override
  State<MessDetailsScreen> createState() => _MessDetailsScreenState();
}

class _MessDetailsScreenState extends State<MessDetailsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.loadMembers(widget.mess.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mess = widget.mess;
    return Scaffold(
      appBar: AppBar(title: Text(mess.name)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mess.name, style: textTheme.headlineSmall),
                      const SizedBox(height: AppSpacing.sm),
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
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'এই কোড দিয়ে অন্যরা মেসে যোগ দিতে পারবে।',
                          style: textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppSecondaryButton(
                          label: 'যোগ দেওয়ার link কপি করুন',
                          icon: Icons.link,
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text:
                                    'https://miladda.rayhanabedin.tech/join/${mess.code}',
                              ),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Link কপি হয়েছে'),
                                ),
                              );
                            }
                          },
                        ),
                      ],
                      if (mess.address != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'ঠিকানা: ${mess.address}',
                          style: textTheme.bodyMedium,
                        ),
                      ],
                      if (mess.description != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(mess.description!, style: textTheme.bodyMedium),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxxl),
                const SectionHeading(title: 'সদস্যরা'),
                const SizedBox(height: AppSpacing.lg),
                if (controller.isLoadingMembers)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xxxl),
                    child: AppLoadingIndicator(),
                  )
                else if (controller.members.isEmpty)
                  const AppCard(
                    child: EmptyState(
                      icon: Icons.group_outlined,
                      title: 'কোনো সদস্য পাওয়া যায়নি',
                      message: 'সদস্য যোগ দিলে এখানে দেখা যাবে।',
                    ),
                  )
                else
                  for (final member in controller.members) ...[
                    AppCard(
                      child: Row(
                        children: [
                          UserAvatar(
                            name: member.name,
                            avatarUrl: member.avatarUrl,
                            radius: 20,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Text(
                              member.name.isEmpty ? 'সদস্য' : member.name,
                              style: textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            [
                              member.role.labelBn,
                              if (member.isOffline) 'ফোন নেই',
                              if (member.canAdd &&
                                  member.role != MessRole.manager)
                                'বিশেষ অনুমতি',
                            ].join(' • '),
                            style: textTheme.bodyMedium,
                          ),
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
                    onPressed: () => controller.loadMembers(mess.id),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
