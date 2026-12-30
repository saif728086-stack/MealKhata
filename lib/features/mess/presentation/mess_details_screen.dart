import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/invite_share.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../domain/mess.dart';
import 'mess_members_screen.dart';
import 'mess_controller.dart';
import 'mess_error_banner.dart';

/// Mess details hub: one "Add Member" card (join code, invite
/// link copy, account-less member add) + member cards below.
class MessDetailsScreen extends StatefulWidget {
  const MessDetailsScreen({
    super.key,
    required this.controller,
    required this.mess,
    this.accountsController,
  });

  final MessController controller;
  final Mess mess;
  final AccountsController? accountsController;

  @override
  State<MessDetailsScreen> createState() => _MessDetailsScreenState();
}

class _MessDetailsScreenState extends State<MessDetailsScreen> {
  @override
  Widget build(BuildContext context) {
    final mess = widget.mess;
    final isManager = mess.myRole == MessRole.manager;
    return Scaffold(
      // Taller bar + 2-line title: a long mess name (and its
      // Bengali line height) was clipped in the default bar.
      appBar: AppBar(
        toolbarHeight: 72,
        title: Text(
          mess.name,
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(height: 1.35),
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
                // One single Add Member card: everything inside.
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14292524),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFFEDD5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person_add_alt_outlined,
                              size: 25,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'সদস্য যোগ করুন',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${mess.name} • আপনার ভূমিকা: '
                                  '${mess.myRole?.labelBn ?? 'সদস্য'}',
                                  maxLines: 2,
                                  softWrap: true,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.45,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (mess.code != null) ...[
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.key_outlined,
                                size: 20,
                                color: AppColors.primaryDark,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'মেস কোড: ${mess.code}',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Share sheet first (WhatsApp/Messenger
                        // straight away), small copy button
                        // beside it keeps the old copy flow.
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => shareInviteLink(
                                  context,
                                  messName: mess.name,
                                  code: mess.code!,
                                ),
                                icon: const Icon(Icons.share_outlined),
                                label: const Text('যোগ দেওয়ার লিংক পাঠান'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  elevation: 8,
                                  shadowColor: AppColors.primary.withValues(
                                    alpha: 0.45,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            IconButton.outlined(
                              tooltip: 'লিংক কপি করুন',
                              onPressed: () =>
                                  copyInviteLink(context, mess.code!),
                              icon: const Icon(Icons.link),
                              style: IconButton.styleFrom(
                                foregroundColor: AppColors.primaryDark,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                padding: const EdgeInsets.all(14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (isManager) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Divider(height: 1, color: Color(0xFFF0E2D4)),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Color(0xFFD1FAE5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.phone_disabled_outlined,
                                size: 21,
                                color: AppColors.textBlack,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ফোন ছাড়া সদস্য যোগ',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textBlack,
                                    ),
                                  ),
                                  Text(
                                    'অ্যাকাউন্ট না থাকলেও শুধু নাম দিয়ে যোগ করুন',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textBlack,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MessMembersScreen(
                                  mess: mess,
                                  controller: controller,
                                  accountsController: widget.accountsController,
                                  initialTab: 1,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.person_add_outlined),
                            label: const Text('নতুন মেম্বার যুক্ত করুন'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryDark,
                              side: const BorderSide(color: AppColors.primary),
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (mess.address != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'ঠিকানা: ${mess.address}',
                          style: TextStyle(color: AppColors.textBlack),
                        ),
                      ],
                      if (mess.description != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          mess.description!,
                          style: TextStyle(color: AppColors.textBlack),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxxl),
                const SectionHeading(title: 'সদস্যরা'),
                const SizedBox(height: AppSpacing.lg),
                MessMembersBody(
                  mess: mess,
                  controller: controller,
                  accountsController: widget.accountsController,
                  showInvite: false,
                  showTabs: false,
                ),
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
