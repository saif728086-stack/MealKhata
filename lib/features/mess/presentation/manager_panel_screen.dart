import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../domain/mess.dart';
import 'mess_controller.dart';

/// Manager panel: daily work, member management, month & settings.
///
/// Actions whose steps have not landed yet say so honestly instead
/// of pretending to work.
class ManagerPanelScreen extends StatelessWidget {
  const ManagerPanelScreen({
    super.key,
    required this.mess,
    required this.accountsController,
    required this.messController,
  });

  final Mess mess;
  final AccountsController accountsController;
  final MessController messController;

  VoidCallback _add(BuildContext context, EntryKind kind) =>
      () =>
          Navigator.of(context)
              .pushNamed(AppRoutes.addEntry, arguments: (kind, mess));

  Future<void> _memberAction(
    BuildContext context, {
    required bool remove,
  }) async {
    await messController.loadMembers(mess.id);
    if (!context.mounted) return;
    final members = messController.members;
    final picked = await showModalBottomSheet<MessMember>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          for (final member in members)
            ListTile(
              title: Text(member.name.isEmpty ? 'সদস্য' : member.name),
              subtitle: Text(member.role.labelBn),
              onTap: () => Navigator.pop(context, member),
            ),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    final ok = remove
        ? await accountsController.removeMember(mess.id, picked.id)
        : await accountsController.setMemberRole(
            mess.id,
            picked.id,
            picked.role == MessRole.manager ? 'member' : 'manager',
          );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'হয়ে গেছে' : (accountsController.errorMessage ?? 'কাজটি হয়নি'),
        ),
      ),
    );
  }

  Future<void> _toggleMonth(BuildContext context) async {
    final closed = await accountsController.monthClosed(mess.id);
    if (!context.mounted) return;
    final ok = await accountsController.setMonthStatus(mess.id, !closed);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (closed ? 'মাস খোলা হয়েছে' : 'মাসের হিসাব বন্ধ হয়েছে')
              : (accountsController.errorMessage ?? 'কাজটি হয়নি'),
        ),
      ),
    );
  }

  void _comingSoon(BuildContext context) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('এই সুবিধা শীঘ্রই আসছে')));
  }

  @override
  Widget build(BuildContext context) {
    final isManager = mess.myRole == MessRole.manager;
    return Scaffold(
      appBar: AppBar(title: const Text('ম্যানেজার প্যানেল')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Text(
            mess.name,
            style: const TextStyle(
              fontSize: 15,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          if (isManager)
            _section(context, 'প্রতিদিনের কাজ', [
              (
                Icons.soup_kitchen_outlined,
                'মিল যোগ করুন',
                'আজকের মিল বসান',
                _add(context, EntryKind.meal),
              ),
              (
                Icons.shopping_cart_outlined,
                'বাজার খরচ যোগ করুন',
                'বাজারের টাকার হিসাব',
                _add(context, EntryKind.bazar),
              ),
              (
                Icons.payments_outlined,
                'জমা যোগ করুন',
                'সদস্যের টাকা জমা',
                _add(context, EntryKind.deposit),
              ),
              (
                Icons.receipt_long_outlined,
                'অন্যান্য খরচ',
                'বিদ্যুৎ, গ্যাস, ওয়াইফাই',
                _add(context, EntryKind.expense),
              ),
            ]),
          _section(context, 'সদস্য ব্যবস্থাপনা', [
            (
              Icons.people_outline,
              'সব সদস্য',
              'তালিকা ও ব্যালান্স',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.messDetails, arguments: mess),
            ),
            if (mess.code != null)
              (
                Icons.link,
                'যোগ দেওয়ার link কপি করুন',
                'কোড: ${mess.code}',
                () async {
                  await Clipboard.setData(
                    ClipboardData(text: 'miladda://join/${mess.code}'),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link কপি হয়েছে')),
                    );
                  }
                },
              ),
            if (isManager)
              (
                Icons.person_remove_outlined,
                'সদস্য সরান',
                'মেস থেকে বাদ দিন',
                () => _memberAction(context, remove: true),
              ),
            if (isManager)
              (
                Icons.workspace_premium_outlined,
                'ম্যানেজার বদলান',
                'দায়িত্ব হস্তান্তর',
                () => _memberAction(context, remove: false),
              ),
          ]),
          _section(context, 'মাস ও সেটিংস', [
            (
              Icons.history,
              'হিসাবের ইতিহাস',
              'সব হিসাব দেখুন ও মুছুন',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.history, arguments: mess),
            ),
            (
              Icons.summarize_outlined,
              'মাসিক রিপোর্ট',
              'সবার ব্যালান্স একসাথে',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.report, arguments: mess),
            ),
            (
              Icons.chat_bubble_outline,
              'মেস চ্যাট',
              'সদস্যদের সাথে কথা বলুন',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.chat, arguments: mess),
            ),
            (
              Icons.shopping_basket_outlined,
              'বাজার ডিউটি',
              'কার কবে বাজার',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.duty, arguments: mess),
            ),
            (
              Icons.campaign_outlined,
              'নোটিশ বোর্ড',
              'মেসের ঘোষণা',
              () =>
                  Navigator.of(context)
                      .pushNamed(AppRoutes.notice, arguments: mess),
            ),
            if (isManager)
              (
                Icons.lock_outline,
                'মাসের হিসাব বন্ধ/খুলুন',
                'বন্ধ মাসে হিসাব বদলানো যাবে না',
                () => _toggleMonth(context),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    List<(IconData, String, String, VoidCallback?)> items,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryDark,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: items[i].$4 ?? () => _comingSoon(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: AppColors.primarySoft,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            items[i].$1,
                            size: 19,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                items[i].$2,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                items[i].$3,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                if (i < items.length - 1)
                  const Divider(height: 1, indent: 68, endIndent: 16),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
      ],
    );
  }
}
