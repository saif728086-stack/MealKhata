import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../accounts/domain/accounts.dart'
    show AccountingPeriod, MemberBalance;
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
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
  final _deciding = <String>{};

  /// Whether a month is currently open; null while loading or
  /// when the check failed (server still guards the start).
  bool? _hasOpenPeriod;
  bool _periodBusy = false;
  Mess get mess => widget.mess;
  AccountsController get accountsController => widget.accountsController;
  MessController get messController => widget.messController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await messController.loadPendingMealRequests(mess.id);
      await messController.loadMembers(mess.id);
      await _loadPeriodState();
    });
  }

  Future<void> _loadPeriodState() async {
    try {
      final periods = await accountsController.periods(mess.id);
      if (mounted) {
        setState(
          () => _hasOpenPeriod = periods.any(
            (AccountingPeriod period) => period.isOpen,
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _hasOpenPeriod = null);
    }
  }

  VoidCallback _add(BuildContext context, EntryKind kind) =>
      () =>
          Navigator.of(context)
              .pushNamed(AppRoutes.addEntry, arguments: (kind, mess));

  /// মাস বন্ধ করুন — any day, no calendar rule (Rayhan
  /// 2026-12-28). Closes the current period, server notifies
  /// every member, the summary is posted into the mess chat
  /// (not PDF to everyone individually), then prompts
  /// নতুন মাস শুরু with the same members.
  Future<void> _closeMonth(BuildContext context) async {
    if (_periodBusy) return;
    final memberCount = messController.members.length;
    final yes = await showConfirmDialog(
      context,
      icon: Icons.lock_outline,
      title: 'মাস বন্ধ করবেন?',
      detail: mess.name,
      warning:
          'যেকোনো দিন মাস বন্ধ করা যাবে। বন্ধ করলে এই মাসে আর '
          'হিসাব যোগ বা বদলানো যাবে না, সব সদস্যের কাছে '
          'notification যাবে আর মাসের সারসংক্ষেপ মেস চ্যাটে '
          'পাঠানো হবে।',
      confirmLabel: 'মাস বন্ধ করুন',
      confirmColor: AppColors.error,
    );
    if (!yes || !context.mounted) return;
    // Balances first, while the period is still open.
    List<MemberBalance> rows = const [];
    try {
      rows = await accountsController.memberBalances(mess.id);
    } catch (_) {
      rows = const [];
    }
    if (!context.mounted) return;
    setState(() => _periodBusy = true);
    final ok = await messController.closeCurrentPeriod(mess.id);
    if (mounted) setState(() => _periodBusy = false);
    await _loadPeriodState();
    if (!context.mounted) return;
    if (!ok) {
      showCompactSnackBar(
        context,
        message: messController.errorMessage ?? 'মাস বন্ধ করা যায়নি',
      );
      return;
    }
    final posted = rows.isEmpty
        ? false
        : await messController.postChatMessage(
            mess.id,
            _monthCloseSummary(rows),
          );
    if (!context.mounted) return;
    showCompactSnackBar(
      context,
      message: posted
          ? 'মাস বন্ধ হয়েছে। সারসংক্ষেপ মেস চ্যাটে পাঠানো হয়েছে।'
          : 'মাস বন্ধ হয়েছে, কিন্তু চ্যাটে সারসংক্ষেপ পাঠানো যায়নি।',
    );
    if (!context.mounted) return;
    final start = await showConfirmDialog(
      context,
      icon: Icons.play_circle_outline,
      title: 'নতুন মাস শুরু করবেন?',
      detail: memberCount > 0
          ? 'আগের $memberCount জন সদস্যই থাকবে'
          : 'আগের সব সদস্যই থাকবে',
      warning: 'নতুন মাসের হিসাব আজ থেকে শুরু হবে। সদস্য বদলাবে না।',
      confirmLabel: 'নতুন মাস শুরু করুন',
      confirmColor: AppColors.success,
    );
    if (!start || !context.mounted) return;
    await _startMonth(context);
  }

  String _monthCloseSummary(List<MemberBalance> rows) {
    double total(double Function(MemberBalance row) pick) =>
        rows.fold(0, (sum, row) => sum + pick(row));
    final totalMeals = total((r) => r.meals);
    final totalDeposits = total((r) => r.deposits);
    final totalCost = total((r) => r.cost);
    String balanceLine(MemberBalance row) => row.balance > 0
        ? '✅ পাওনা: ${formatAmount(row.balance)} টাকা'
        : row.balance < 0
        ? '🔴 বাকি: ${formatAmount(-row.balance)} টাকা'
        : '✅ হিসাব মিলেছে';
    final lines = <String>[
      '📋 মাস বন্ধ হয়েছে',
      '🏠 ${mess.name}',
      '━━━━━━━━━━━━',
      '🍚 মোট মিল: ${formatAmount(totalMeals)}',
      '💰 মোট জমা: ${formatAmount(totalDeposits)} টাকা',
      '🛒 মোট খরচ: ${formatAmount(totalCost)} টাকা',
      '━━━━━━━━━━━━',
      '👥 সদস্যদের হিসাব',
      for (final (index, row) in rows.indexed) ...[
        '',
        '${index + 1}. ${row.name}',
        '   🍚 মিল: ${formatAmount(row.meals)}',
        '   💰 জমা: ${formatAmount(row.deposits)} টাকা',
        '   🛒 খরচ: ${formatAmount(row.cost)} টাকা',
        '   ${balanceLine(row)}',
      ],
      '',
      '━━━━━━━━━━━━',
      '📄 বিস্তারিত PDF: মাসিক রিপোর্ট থেকে নামানো যাবে।',
    ];
    final text = lines.join('\n');
    // mess_messages body limit is 1000 chars. With many
    // members fall back to one compact line per member so
    // nobody is cut off mid-list.
    if (text.length <= 1000) return text;
    final compact = <String>[
      '📋 মাস বন্ধ হয়েছে — ${mess.name}',
      '🍚 মোট মিল: ${formatAmount(totalMeals)} | '
          '💰 জমা: ${formatAmount(totalDeposits)} | '
          '🛒 খরচ: ${formatAmount(totalCost)} টাকা',
      '',
      for (final row in rows)
        '👤 ${row.name}: মিল ${formatAmount(row.meals)}, '
            'জমা ${formatAmount(row.deposits)}, '
            'খরচ ${formatAmount(row.cost)}, '
            '${row.balance > 0
                ? 'পাওনা ${formatAmount(row.balance)}'
                : row.balance < 0
                ? 'বাকি ${formatAmount(-row.balance)}'
                : 'হিসাব মিলেছে'}',
      '',
      '📄 বিস্তারিত PDF: মাসিক রিপোর্ট থেকে নামানো যাবে।',
    ].join('\n');
    return compact.length <= 1000 ? compact : '${compact.substring(0, 997)}...';
  }

  Future<void> _startMonth(BuildContext context) async {
    if (_periodBusy) return;
    if (_hasOpenPeriod == true) {
      showCompactSnackBar(
        context,
        message:
            'চলমান মাস এখনো বন্ধ হয়নি। আগে মাস বন্ধ করুন, '
            'তারপর নতুন মাস শুরু করা যাবে।',
      );
      return;
    }
    setState(() => _periodBusy = true);
    final ok = await messController.startNewPeriod(mess.id);
    if (mounted) setState(() => _periodBusy = false);
    await _loadPeriodState();
    if (!context.mounted) return;
    showCompactSnackBar(
      context,
      message: ok
          ? 'নতুন মাস শুরু হয়েছে। আগের সদস্যরাই আছে।'
          : (messController.errorMessage ?? 'নতুন মাস শুরু করা যায়নি'),
    );
    if (ok) {
      await accountsController.loadSummary(mess.id);
      await accountsController.loadMemberBalances(mess.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager = mess.myRole == MessRole.manager;
    return Scaffold(
      appBar: AppBar(title: const Text('মেস ম্যানেজমেন্ট')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primaryDark,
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
                'মাস বন্ধ করুন',
                _hasOpenPeriod == false
                    ? 'কোনো চলমান মাস নেই — আগে নতুন মাস শুরু করুন'
                    : 'যেকোনো দিন বন্ধ করা যাবে, সারসংক্ষেপ চ্যাটে যাবে',
                _periodBusy || _hasOpenPeriod == false
                    ? () => showCompactSnackBar(
                        context,
                        message:
                            'কোনো চলমান মাস নেই। আগে নতুন মাস '
                            'শুরু করুন।',
                      )
                    : () => _closeMonth(context),
              ),
            if (isManager)
              (
                Icons.play_circle_outline,
                'নতুন মাস শুরু করুন',
                _hasOpenPeriod == true
                    ? 'চলমান মাস বন্ধ না করলে নতুন মাস শুরু হবে না'
                    : 'আগের সব সদস্য নিয়েই নতুন মাস',
                _periodBusy || _hasOpenPeriod == true
                    ? () => showCompactSnackBar(
                        context,
                        message:
                            'চলমান মাস এখনো বন্ধ হয়নি। আগে মাস '
                            'বন্ধ করুন, তারপর নতুন মাস শুরু করা যাবে।',
                      )
                    : () async {
                        final yes = await showConfirmDialog(
                          context,
                          icon: Icons.play_circle_outline,
                          title: 'নতুন মাস শুরু করবেন?',
                          detail: mess.name,
                          warning:
                              'আগের সব সদস্যই থাকবে। নতুন মাসের হিসাব '
                              'আজ থেকে শুরু হবে।',
                          confirmLabel: 'নতুন মাস শুরু করুন',
                          confirmColor: AppColors.success,
                        );
                        if (yes && context.mounted) {
                          await _startMonth(context);
                        }
                      },
              ),
          ]),
        ],
      ),
    );
  }

  String _fmtDate(DateTime date) => formatBanglaDate(date);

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
                  color: AppColors.textBlack,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textBlack,
                                ),
                              ),
                              Text(
                                '${_fmtDate(request.date)} — মিল '
                                '${request.mealOn ? 'চালু (${formatAmount(request.quantity)})' : 'বন্ধ'}'
                                '${request.note == null ? '' : ' • ${request.note}'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _deciding.contains(request.id)
                                  ? null
                                  : () => _decideMeal(context, request, true),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.success,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              icon: const Icon(Icons.check_rounded, size: 19),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'অনুমোদন করুন',
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 50,
                            child: OutlinedButton.icon(
                              onPressed: _deciding.contains(request.id)
                                  ? null
                                  : () => _decideMeal(context, request, false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                backgroundColor: AppColors.errorSoft,
                                side: const BorderSide(color: AppColors.error),
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              icon: const Icon(Icons.close_rounded, size: 19),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'বাতিল করুন',
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Future<void> _decideMeal(
    BuildContext context,
    MealRequest request,
    bool approve,
  ) async {
    final yes = await showConfirmDialog(
      context,
      icon: approve ? Icons.check_rounded : Icons.close_rounded,
      iconColor: approve ? AppColors.success : AppColors.error,
      iconBackground: approve ? const Color(0xFFDCFCE7) : AppColors.errorSoft,
      title: approve ? 'অনুমোদন করবেন?' : 'রিকুয়েস্ট বাতিল করবেন?',
      detail: request.requesterName.isEmpty ? 'সদস্য' : request.requesterName,
      confirmLabel: approve ? 'অনুমোদন করুন' : 'বাতিল করুন',
      confirmColor: approve ? AppColors.success : AppColors.error,
    );
    if (!yes || _deciding.contains(request.id)) return;
    setState(() => _deciding.add(request.id));
    final ok = await messController.decideMealRequest(
      mess.id,
      request.id,
      approve,
    );
    if (mounted) setState(() => _deciding.remove(request.id));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (approve ? 'অনুমোদন হয়েছে' : 'রিকুয়েস্ট বাতিল হয়েছে')
                : 'কাজটি হয়নি',
          ),
        ),
      );
    }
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
              color: AppColors.textBlack,
            ),
          ),
        ),
        for (var i = 0; i < items.length; i++)
          Opacity(
            // Blocked month actions look disabled; tapping
            // still explains why (snackbar from the item).
            opacity:
                items[i].$3.contains('বন্ধ না করলে') ||
                    items[i].$3.startsWith('কোনো চলমান মাস নেই')
                ? 0.45
                : 1,
            child: Container(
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
                                  color: AppColors.textBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          size: 21,
                          color: AppColors.textBlack,
                        ),
                      ],
                    ),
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
