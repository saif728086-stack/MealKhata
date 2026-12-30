import 'package:material_ui/material_ui.dart';

import '../../../core/live_refresh.dart';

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
  final _live = LiveRefresher();

  // মেস সেটিংস form state, seeded from the mess.
  late final _messNameController = TextEditingController(
    text: widget.mess.name,
  );
  late String _currency = widget.mess.currency;
  bool _settingsBusy = false;

  @override
  void dispose() {
    _live.dispose();
    _messNameController.dispose();
    super.dispose();
  }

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
    // Pending requests, members and period state stay latest;
    // settings form text is never touched.
    _live.start(() async {
      if (_deciding.isNotEmpty || _periodBusy || _settingsBusy) return;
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
            _monthCloseSummary(rows, closedAt: DateTime.now()),
          );
    if (!context.mounted) return;
    showCompactSnackBar(
      context,
      message: posted
          ? 'মাস বন্ধ হয়েছে। সারসংক্ষেপ মেস চ্যাটে পাঠানো হয়েছে।'
          : 'মাস বন্ধ হয়েছে, কিন্তু চ্যাটে সারসংক্ষেপ পাঠানো যায়নি।',
    );
    if (!context.mounted) return;
    final transfer = await _showNewMonthSheet(context, memberCount);
    if (transfer == null || !context.mounted) return;
    await _startMonth(context, transferBalance: transfer);
  }

  String _monthCloseSummary(List<MemberBalance> rows, {DateTime? closedAt}) {
    double total(double Function(MemberBalance row) pick) =>
        rows.fold(0, (sum, row) => sum + pick(row));
    final totalMeals = total((r) => r.meals);
    final totalDeposits = total((r) => r.deposits);
    final totalCost = total((r) => r.cost);
    String balanceLine(MemberBalance row) => row.balance > 0
        ? '✅ পাবে: ${formatAmount(row.balance)} টাকা'
        : row.balance < 0
        ? '🔴 দেবে: ${formatAmount(-row.balance)} টাকা'
        : '✅ হিসাব মিলেছে';
    final lines = <String>[
      '📋 মাস বন্ধ হয়েছে',
      '🏠 ${mess.name}',
      if (closedAt != null) '🕐 বন্ধ হয়েছে: ${formatBanglaDateTime(closedAt)}',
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
      if (closedAt != null) '🕐 বন্ধ হয়েছে: ${formatBanglaDateTime(closedAt)}',
      '🍚 মোট মিল: ${formatAmount(totalMeals)} | '
          '💰 জমা: ${formatAmount(totalDeposits)} | '
          '🛒 খরচ: ${formatAmount(totalCost)} টাকা',
      '',
      for (final row in rows)
        '👤 ${row.name}: মিল ${formatAmount(row.meals)}, '
            'জমা ${formatAmount(row.deposits)}, '
            'খরচ ${formatAmount(row.cost)}, '
            '${row.balance > 0
                ? 'পাবে ${formatAmount(row.balance)}'
                : row.balance < 0
                ? 'দেবে ${formatAmount(-row.balance)}'
                : 'হিসাব মিলেছে'}',
      '',
      '📄 বিস্তারিত PDF: মাসিক রিপোর্ট থেকে নামানো যাবে।',
    ].join('\n');
    return compact.length <= 1000 ? compact : '${compact.substring(0, 997)}...';
  }

  /// নতুন মাস শুরু screen (Mess Manager layout, cream/orange):
  /// balance transfer option cards, info banner, orange button.
  /// Returns true = transfer, false = fresh start, null = cancel.
  Future<bool?> _showNewMonthSheet(
    BuildContext context,
    int memberCount,
  ) async {
    var transfer = true;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Widget option({
            required bool value,
            required IconData icon,
            required String title,
            required String subtitle,
          }) {
            final selected = transfer == value;
            return Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setSheetState(() => transfer = value),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected ? AppColors.primary : AppColors.border,
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.primarySoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: AppColors.primaryDark),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textBlack,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: AppColors.textBlack,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: selected
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'নতুন মাস শুরু করুন',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    memberCount > 0
                        ? '${mess.name} • আগের $memberCount জন সদস্যই থাকবে'
                        : '${mess.name} • আগের সব সদস্যই থাকবে',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'ব্যালেন্স ট্রান্সফার',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const SizedBox(height: 10),
                  option(
                    value: true,
                    icon: Icons.swap_horiz_outlined,
                    title: 'ব্যালেন্স ট্রান্সফার করুন',
                    subtitle:
                        'আগের মাসে যার পাবে/দেবে আছে, তা নতুন '
                        'মাসের হিসাবেও থাকবে।',
                  ),
                  const SizedBox(height: 12),
                  option(
                    value: false,
                    icon: Icons.restart_alt_outlined,
                    title: 'ব্যালেন্স ছাড়া শুরু করুন',
                    subtitle:
                        'সবার ব্যালেন্স 0 থেকে নতুন মাস শুরু হবে। '
                        'আগের মাসের হিসাব আগের মতোই থাকবে।',
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: AppColors.primaryDark,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'নতুন মাসের হিসাব আজ থেকে শুরু হবে। '
                            'সদস্য বদলাবে না, সবাই notification পাবে।',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AppColors.textBlack,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textBlack,
                            side: const BorderSide(color: AppColors.border),
                            minimumSize: const Size(0, 54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Text('বাতিল'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.pop(sheetContext, transfer),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 54),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('নতুন মাস শুরু করুন'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _startMonth(
    BuildContext context, {
    bool transferBalance = false,
  }) async {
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
    final ok = await messController.startNewPeriod(
      mess.id,
      transferBalance: transferBalance,
    );
    if (mounted) setState(() => _periodBusy = false);
    await _loadPeriodState();
    if (!context.mounted) return;
    showCompactSnackBar(
      context,
      message: ok
          ? (transferBalance
                ? 'নতুন মাস শুরু হয়েছে, আগের ব্যালেন্স ট্রান্সফার হয়েছে।'
                : 'নতুন মাস শুরু হয়েছে। আগের সদস্যরাই আছে।')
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
          _messSettingsSection(context, isManager),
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
                'ডিউটি দিয়ে বাজার করান',
                () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.duty, arguments: mess),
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
              'সবার ব্যালেন্স একসাথে',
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
                        final transfer = await _showNewMonthSheet(
                          context,
                          messController.members.length,
                        );
                        if (transfer != null && context.mounted) {
                          await _startMonth(context, transferBalance: transfer);
                        }
                      },
              ),
          ]),
        ],
      ),
    );
  }

  /// মেস সেটিংস (Mess Manager layout, cream/orange): মেসের
  /// নাম, মুদ্রা, info banner, orange
  /// পরিবর্তন করুন button. Manager edits; members see values.
  Widget _messSettingsSection(BuildContext context, bool isManager) {
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textBlack,
        ),
      ),
    );
    InputDecoration decoration({Widget? suffixIcon}) => InputDecoration(
      filled: true,
      fillColor: AppColors.background,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
    );
    const currencies = [('৳', '৳ টাকা'), ('\$', '\$ ডলার'), ('₹', '₹ রুপি')];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            'মেস সেটিংস',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textBlack,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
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
              label('মেসের নাম'),
              TextField(
                controller: _messNameController,
                enabled: isManager && !_settingsBusy,
                decoration: decoration(),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textBlack,
                ),
              ),
              const SizedBox(height: 18),
              label('মুদ্রা'),
              DropdownButtonFormField<String>(
                initialValue: currencies.any((c) => c.$1 == _currency)
                    ? _currency
                    : '৳',
                decoration: decoration(),
                icon: const Icon(
                  Icons.arrow_drop_down,
                  color: AppColors.primaryDark,
                ),
                items: [
                  for (final currency in currencies)
                    DropdownMenuItem(
                      value: currency.$1,
                      child: Text(currency.$2),
                    ),
                ],
                onChanged: isManager && !_settingsBusy
                    ? (value) {
                        if (value != null) {
                          setState(() => _currency = value);
                        }
                      }
                    : null,
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: AppColors.primaryDark,
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'মেসের নাম আর মুদ্রা বদলালে সবার app-এ '
                        'দেখাবে। শুধু ম্যানেজার সেটিংস বদলাতে '
                        'পারবেন।',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: AppColors.textBlack,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (isManager) ...[
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton(
                    onPressed: _settingsBusy
                        ? null
                        : () async {
                            final name = _messNameController.text.trim();
                            if (name.isEmpty) {
                              showCompactSnackBar(
                                context,
                                message: 'মেসের নাম দিন',
                              );
                              return;
                            }
                            setState(() => _settingsBusy = true);
                            final ok = await messController.updateMessSettings(
                              mess.id,
                              name: name,
                              currency: _currency,
                            );
                            if (!mounted) return;
                            setState(() => _settingsBusy = false);
                            if (!context.mounted) return;
                            showCompactSnackBar(
                              context,
                              message: ok
                                  ? 'মেস সেটিংস পরিবর্তন হয়েছে'
                                  : (messController.errorMessage ??
                                        'সেটিংস পরিবর্তন করা যায়নি'),
                            );
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: _settingsBusy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text('পরিবর্তন করুন'),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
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
      showCompactSnackBar(
        context,
        message: ok
            ? (approve ? 'অনুমোদন হয়েছে' : 'রিকুয়েস্ট বাতিল হয়েছে')
            : 'কাজটি হয়নি',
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
