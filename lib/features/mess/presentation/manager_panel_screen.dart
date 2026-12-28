import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/mess.dart';
import 'mess_controller.dart';

/// Manager panel: daily work, member management, month & settings.
///
/// Actions whose steps have not landed yet say so honestly instead
/// of pretending to work.
class ManagerPanelScreen extends StatefulWidget {
  const ManagerPanelScreen({
    super.key,
    required this.mess,
    required this.accountsController,
    required this.messController,
  });

  final Mess mess;
  final AccountsController accountsController;
  final MessController messController;

  @override
  State<ManagerPanelScreen> createState() => _ManagerPanelScreenState();
}

class _ManagerPanelScreenState extends State<ManagerPanelScreen> {
  Mess get mess => widget.mess;
  AccountsController get accountsController => widget.accountsController;
  MessController get messController => widget.messController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await messController.loadPendingMembers(mess.id);
      await messController.loadPendingMealRequests(mess.id);
      await messController.loadMembers(mess.id);
    });
  }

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
              subtitle: Text(
                member.isOffline
                    ? '${member.role.labelBn} • ফোন নেই'
                    : member.role.labelBn,
              ),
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

  Future<void> _addOfflineMember(BuildContext context) async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ফোন ছাড়া সদস্য যোগ'),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'সদস্যের নাম',
            hintText: 'যেমন: করিম',
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text),
            child: const Text('যোগ করুন'),
          ),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final ok = await messController.addOfflineMember(mess.id, name);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'সদস্য যোগ হয়েছে'
              : (messController.errorMessage ?? 'কাজটি হয়নি'),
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

  @override
  Widget build(BuildContext context) {
    final isManager = mess.myRole == MessRole.manager;
    return Scaffold(
      appBar: AppBar(title: const Text('ম্যানেজার প্যানেল')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.primaryDark],
              ),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.home_outlined,
                    color: Colors.white,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        mess.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        mess.myRole?.labelBn ?? '',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFFFEDD5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (isManager)
            ListenableBuilder(
              listenable: messController,
              builder: (context, _) {
                final pending = messController.pendingMembers;
                if (pending.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 12),
                      child: Text(
                        'যোগ দেওয়ার অনুরোধ (${pending.length})',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    for (final member in pending)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x0D292524),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            UserAvatar(
                              name: member.name,
                              avatarUrl: member.avatarUrl,
                              radius: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                member.name.isEmpty ? 'সদস্য' : member.name,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.error,
                              ),
                              tooltip: 'বাতিল করুন',
                              onPressed: () async {
                                final ok = await messController.rejectMember(
                                  mess.id,
                                  member.id,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? 'অনুরোধ বাতিল হয়েছে'
                                            : 'কাজটি হয়নি',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                            FilledButton(
                              onPressed: () async {
                                final ok = await messController.approveMember(
                                  mess.id,
                                  member.id,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok ? 'অনুমোদন হয়েছে' : 'কাজটি হয়নি',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: const Text('অনুমোদন'),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],
                );
              },
            ),
          if (isManager) _mealRequestsSection(context),
          if (mess.canAddEntries)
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
                    ClipboardData(
                      text:
                          'https://miladda.rayhanabedin.tech/join/${mess.code}',
                    ),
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
                Icons.person_add_alt_outlined,
                'ফোন ছাড়া সদস্য যোগ',
                'শুধু নাম দিয়ে যোগ করুন',
                () => _addOfflineMember(context),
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
          if (isManager) _permissionSection(context),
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

  String _fmtDate(DateTime date) => '${date.day}/${date.month}/${date.year}';

  /// Pending meal requests with approve/reject (manager only).
  Widget _mealRequestsSection(BuildContext context) {
    return ListenableBuilder(
      listenable: messController,
      builder: (context, _) {
        final requests = messController.pendingMealRequests;
        if (requests.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'মিল রিকুয়েস্ট (${requests.length})',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            for (final request in requests)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D292524),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    UserAvatar(
                      name: request.requesterName,
                      avatarUrl: request.requesterAvatarUrl,
                      radius: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            request.requesterName.isEmpty
                                ? 'সদস্য'
                                : request.requesterName,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${_fmtDate(request.date)} — মিল '
                            '${request.mealOn ? 'চালু (${request.quantity})' : 'বন্ধ'}'
                            '${request.note == null ? '' : ' • ${request.note}'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.error,
                      ),
                      tooltip: 'বাতিল করুন',
                      onPressed: () async {
                        final ok = await messController.decideMealRequest(
                          mess.id,
                          request.id,
                          false,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok ? 'রিকুয়েস্ট বাতিল হয়েছে' : 'কাজটি হয়নি',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    FilledButton(
                      onPressed: () async {
                        final ok = await messController.decideMealRequest(
                          mess.id,
                          request.id,
                          true,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok ? 'অনুমোদন হয়েছে' : 'কাজটি হয়নি',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('অনুমোদন'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  /// Special permission switches: a member with this on can add
  /// entries like the manager (free premium feature).
  Widget _permissionSection(BuildContext context) {
    return ListenableBuilder(
      listenable: messController,
      builder: (context, _) {
        final members = messController.members
            .where((m) => m.role != MessRole.manager)
            .toList();
        if (members.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'বিশেষ অনুমতি (হিসাব যোগ)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            for (final member in members)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D292524),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    UserAvatar(
                      name: member.name,
                      avatarUrl: member.avatarUrl,
                      radius: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name.isEmpty ? 'সদস্য' : member.name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            member.canAdd
                                ? 'ম্যানেজারের মতো হিসাব যোগ করতে পারে'
                                : 'শুধু হিসাব দেখতে পারে',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: member.canAdd,
                      activeTrackColor: AppColors.primary,
                      onChanged: (value) async {
                        final ok = await messController.setMemberCanAdd(
                          mess.id,
                          member.id,
                          value,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? (value
                                          ? 'বিশেষ অনুমতি দেওয়া হয়েছে'
                                          : 'বিশেষ অনুমতি বাতিল হয়েছে')
                                    : 'কাজটি হয়নি',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    List<(IconData, String, String, VoidCallback?)> items,
  ) {
    const colors = [
      Color(0xFFFFEDD5),
      Color(0xFFDBEAFE),
      Color(0xFFD1FAE5),
      Color(0xFFFEF3C7),
      Color(0xFFEDE9FF),
      Color(0xFFFFE4E6),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        for (var i = 0; i < items.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D292524),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: items[i].$4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: colors[i % colors.length],
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          items[i].$1,
                          size: 22,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].$2,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].$3,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        size: 21,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}
