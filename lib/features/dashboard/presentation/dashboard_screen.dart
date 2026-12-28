import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/app_update.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_action_button.dart';
import '../../mess/presentation/mess_controller.dart';
import '../../mess/presentation/mess_error_banner.dart';

/// Dashboard in the approved design (2026-12-27): profile header,
/// month pill, pastel summary cards, gradient "আমার হিসাব" card,
/// quick actions and bottom navigation.
///
/// Figures show 0.00 until the meal/bazar/deposit steps land;
/// nothing is invented.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.authController,
    required this.messController,
    required this.accountsController,
  });

  final AuthController authController;
  final MessController messController;
  final AccountsController accountsController;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  bool _refreshing = false;
  final ScrollController _scrollController = ScrollController();
  String? _lastMessId;

  Future<void> _refreshAll() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      // Avatar is decoration: never let it block (or hang) the
      // mess load behind it on a dead connection.
      () async {
        try {
          await widget.authController.loadAvatarUrl();
        } catch (_) {
          // Decoration only.
        }
      }();
      await widget.messController.loadMyMesses();
      final messes = widget.messController.myMesses;
      if (messes.isNotEmpty) {
        await widget.accountsController.loadSummary(messes.first.id);
        await widget.accountsController.loadMemberBalances(messes.first.id);
        await widget.messController.loadMembers(messes.first.id);
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _pushAndRefresh(String route, [Object? args]) async {
    await Navigator.of(context).pushNamed(route, arguments: args);
    if (mounted) await _refreshAll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAll();
  }

  void _onMessChanged() {
    final messes = widget.messController.myMesses;
    final messId = messes.isEmpty ? null : messes.first.id;
    if (messId == _lastMessId) return;
    _lastMessId = messId;
    // A mess created/joined while the dashboard was underneath
    // must load its summary and balances; otherwise the summary
    // section would stay on skeleton forever.
    if (messId != null && !_refreshing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refreshAll();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.messController.removeListener(_onMessChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _goHome() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
    _refreshAll();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.messController.addListener(_onMessChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshAll());
  }

  void _reloadMess() => widget.messController.loadMyMesses();

  String get _monthLabel =>
      formatBanglaMonth(widget.accountsController.selectedMonth);

  @override
  Widget build(BuildContext context) {
    final user = widget.authController.currentUser;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'সদস্য';

    return Scaffold(
      drawer: ListenableBuilder(
        listenable: widget.messController,
        builder: (context, _) => _drawer(name),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.messController,
            widget.accountsController,
          ]),
          builder: (context, _) {
            final controller = widget.messController;
            final mess = controller.myMesses.isEmpty
                ? null
                : controller.myMesses.first;
            return RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _refreshAll,
              child: ListView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                key: const PageStorageKey('dashboard'),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                children: [
                  _header(name, mess),
                  if (controller.isOfflineCached ||
                      widget.accountsController.isShowingCached) ...[
                    const SizedBox(height: 14),
                    const OfflineBanner(),
                  ],
                  const SizedBox(height: 12),
                  if (!controller.hasLoadedMesses ||
                      (controller.isLoadingMesses &&
                          mess == null &&
                          controller.pendingRequest == null))
                    const DashboardSkeleton()
                  else if (mess == null && controller.errorMessage != null) ...[
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xl,
                        vertical: AppSpacing.xxxl,
                      ),
                      child: ErrorState(
                        title: 'ইন্টারনেট সংযোগ নেই',
                        message: controller.errorMessage!,
                        onRetry: _refreshAll,
                        secondaryLabel: 'সর্বশেষ ডিটেইলস',
                        onSecondary: () async {
                          final shown = await controller
                              .showLastCachedDetails();
                          if (!context.mounted) return;
                          if (shown) {
                            final cachedMess = controller.myMesses.first;
                            await widget.accountsController.loadSummary(
                              cachedMess.id,
                            );
                            await widget.accountsController.loadMemberBalances(
                              cachedMess.id,
                            );
                            await controller.loadMembers(cachedMess.id);
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('আগের কোনো তথ্য সংরক্ষিত নেই'),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ] else if (mess == null &&
                      controller.pendingRequest != null) ...[
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.hourglass_top_rounded,
                            size: 44,
                            color: AppColors.primary,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'অনুরোধ পাঠানো হয়েছে',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${controller.pendingRequest!.name} মেসে যোগ '
                            'দেওয়ার অনুরোধ ম্যানেজারের অনুমোদনের '
                            'অপেক্ষায় আছে।',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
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
                    ),
                  ] else if (mess == null) ...[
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
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    MessActionButton(controller: controller),
                  ] else ...[
                    if (mess.myRole == MessRole.manager &&
                        controller.pendingMembers.isNotEmpty) ...[
                      Material(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          // Accept/reject lives in the mess details
                          // member hub, not the manager panel.
                          onTap: () =>
                              _pushAndRefresh(AppRoutes.messDetails, mess),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_add_alt_1_outlined,
                                  color: AppColors.primaryDark,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'যোগ দেওয়ার অনুরোধ '
                                    '(${controller.pendingMembers.length}) — '
                                    'অনুমোদন করুন',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textBlack,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (mess.myRole == MessRole.manager &&
                        controller.pendingMealRequests.isNotEmpty) ...[
                      Material(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () =>
                              _pushAndRefresh(AppRoutes.managerPanel, mess),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.restaurant_outlined,
                                  color: AppColors.primaryDark,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'মিল রিকুয়েস্ট '
                                    '(${controller.pendingMealRequests.length}) — '
                                    'অনুমোদন করুন',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textBlack,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _monthRow(mess),
                    const SizedBox(height: 12),
                    _summarySection(mess),
                    const SizedBox(height: 16),
                    const Text(
                      'কুইক অ্যাকশন',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textBlack,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _quickActions(mess),
                    const SizedBox(height: 18),
                    _memberCards(mess),
                  ],
                  if (controller.errorMessage != null && mess != null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    MessErrorBanner(message: controller.errorMessage!),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: AppSecondaryButton(
                            label: 'আবার চেষ্টা করুন',
                            icon: Icons.refresh,
                            onPressed: _refreshAll,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: AppSecondaryButton(
                            label: 'সর্বশেষ ডিটেইলস',
                            icon: Icons.history,
                            onPressed: () async {
                              final shown = await controller
                                  .showLastCachedDetails();
                              if (!context.mounted) return;
                              if (shown) {
                                final cachedMess = controller.myMesses.first;
                                await widget.accountsController.loadSummary(
                                  cachedMess.id,
                                );
                                await widget.accountsController
                                    .loadMemberBalances(cachedMess.id);
                                await controller.loadMembers(cachedMess.id);
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'আগের কোনো তথ্য সংরক্ষিত নেই',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: widget.messController,
        builder: (context, _) => _bottomNav(),
      ),
    );
  }

  String _fmt(double value) {
    const digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    final text = value.toStringAsFixed(2);
    return text.split('').map((c) {
      final i = int.tryParse(c);
      return i == null ? c : digits[i];
    }).join();
  }

  String _fmtInt(double value) =>
      value == value.roundToDouble() ? _fmt(value).split('.')[0] : _fmt(value);

  Widget _header(String name, Mess? mess) {
    return Row(
      children: [
        Builder(
          builder: (context) => _iconBox(
            Icons.menu,
            onTap: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textBlack,
                ),
              ),
              Text(
                mess?.myRole?.labelBn ?? 'মিল আড্ডা',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
        _iconBox(
          Icons.chat_bubble_outline,
          onTap: mess == null
              ? _reloadMess
              : () => _pushAndRefresh(AppRoutes.chat, mess),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _pushAndRefresh(AppRoutes.profile, mess),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: UserAvatar(
                name: name,
                avatarUrl: widget.authController.currentUser?.avatarUrl,
                radius: 20,
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _iconBox(IconData icon, {required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 21, color: AppColors.textPrimary),
        ),
      ),
    );
  }

  Widget _monthRow(Mess mess) {
    final accounts = widget.accountsController;
    final isCurrent = accounts.isCurrentMonth;
    Widget arrow(IconData icon, int delta, bool enabled) {
      return InkWell(
        onTap: enabled
            ? () async {
                if (accounts.changeMonth(delta)) await _refreshAll();
              }
            : null,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            icon,
            size: 20,
            color: enabled ? Colors.white : Colors.white38,
          ),
        ),
      );
    }

    return Row(
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.textPrimary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  arrow(Icons.chevron_left, -1, true),
                  const Icon(
                    Icons.calendar_month,
                    size: 15,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _monthLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  arrow(Icons.chevron_right, 1, !isCurrent),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isCurrent
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFFFF1E6),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.circle,
                size: 8,
                color: isCurrent ? AppColors.success : AppColors.primaryDark,
              ),
              const SizedBox(width: 6),
              Text(
                isCurrent ? 'চলমান' : 'আগের মাস',
                style: TextStyle(
                  color: isCurrent ? AppColors.success : AppColors.primaryDark,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        Flexible(
          child: TextButton(
            onPressed: () => _pushAndRefresh(AppRoutes.detailedAccount, mess),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('বিস্তারিত হিসাব →', maxLines: 1),
            ),
          ),
        ),
      ],
    );
  }

  /// Dark floating tooltip explaining one summary figure, with the
  /// মিল আড্ডা three-bars mini logo.
  void _showFormula(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF292524),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          duration: const Duration(seconds: 4),
          content: Row(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (height, color) in [
                    (11.0, AppColors.primaryLight),
                    (17.0, AppColors.primary),
                    (24.0, Colors.white),
                  ])
                    Container(
                      width: 6,
                      height: height,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  /// Summary figures only render after a successful (or cached)
  /// load. A failed load shows an error with retry instead of
  /// silently presenting the default zero summary as real data.
  Widget _summarySection(Mess mess) {
    final accounts = widget.accountsController;
    if (!accounts.hasLoadedSummary && accounts.isLoadingSummary) {
      return const ListSkeleton(count: 2);
    }
    if (!accounts.hasLoadedSummary && accounts.summaryErrorMessage != null) {
      return AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.xl,
        ),
        child: ErrorState(
          title: 'হিসাব আনা যায়নি',
          message: accounts.summaryErrorMessage!,
          onRetry: _refreshAll,
        ),
      );
    }
    if (!accounts.hasLoadedSummary) {
      return const ListSkeleton(count: 2);
    }
    return Column(
      children: [
        if (accounts.summaryErrorMessage != null) ...[
          MessErrorBanner(message: accounts.summaryErrorMessage!),
          const SizedBox(height: 10),
          AppSecondaryButton(
            label: 'আবার চেষ্টা করুন',
            icon: Icons.refresh,
            onPressed: _refreshAll,
          ),
          const SizedBox(height: 12),
        ],
        _summaryCards(mess),
        const SizedBox(height: 12),
        _myAccountCard(),
      ],
    );
  }

  Widget _summaryCards(Mess mess) {
    final summary = widget.accountsController.summary;
    final totalCost = summary.totalBazar + summary.totalExpenses;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F292524),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -30,
            right: -20,
            child: Container(
              width: 130,
              height: 130,
              decoration: const BoxDecoration(
                color: Color(0xFFFFEDD5),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.shield_outlined,
                                  color: Colors.white,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  mess.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: () => _showFormula(
                              'মেস ব্যালান্স = মোট জমা − মোট খরচ',
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${_fmt(summary.messBalance)}৳',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textBlack,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'মেস ব্যালান্স',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () =>
                          _showFormula('মিল রেট = মোট বাজার ÷ মোট মিল'),
                      child: Container(
                        width: 96,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.calculate_outlined,
                                size: 18,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${_fmt(summary.mealRate)}৳',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textBlack,
                                ),
                              ),
                            ),
                            const Text(
                              'মিল রেট',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textBlack,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F5F3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _stat(
                          Icons.soup_kitchen_outlined,
                          const Color(0xFFEDE9FF),
                          _fmt(summary.totalMeals),
                          'মোট মিল',
                        ),
                      ),
                      Container(width: 1, height: 34, color: AppColors.border),
                      const SizedBox(width: 16),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showFormula('মিল খরচ = মোট বাজার'),
                          child: _stat(
                            Icons.shopping_cart_outlined,
                            const Color(0xFFFFE4E6),
                            '${_fmt(summary.totalBazar)}৳',
                            'মিল খরচ',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _labelAmount(
                        'মোট বাজার',
                        '${_fmt(summary.totalBazar)}৳',
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showFormula(
                          'অন্যান্য খরচ = বিদ্যুৎ, গ্যাস, ওয়াইফাই ইত্যাদি',
                        ),
                        child: _labelAmount(
                          'অন্যান্য খরচ',
                          '${_fmt(summary.totalExpenses)}৳',
                        ),
                      ),
                    ),
                    Expanded(
                      child: _labelAmount(
                        'মোট খরচ',
                        '${_fmt(totalCost)}৳',
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () =>
                            _showFormula('মেসের মোট জমা = সবার জমা একসাথে'),
                        child: _labelAmount(
                          '↓ মেসের মোট জমা',
                          '${_fmt(summary.totalDeposits)}৳',
                        ),
                      ),
                    ),
                    Expanded(
                      child: _labelAmount(
                        '↑ মোট খরচ',
                        '${_fmt(totalCost)}৳',
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, Color color, String value, String label) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 18),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textBlack,
                  ),
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textBlack,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _labelAmount(String label, String value, {bool alignEnd = false}) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textBlack),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
            ),
          ),
        ),
      ],
    );
  }

  Widget _myAccountCard() {
    return GestureDetector(
      onTap: () => _showFormula('আমার ব্যালান্স = আমার জমা − আমার খরচ'),
      child: _myAccountCardBody(),
    );
  }

  Widget _myAccountCardBody() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'আমার হিসাব',
                  style: TextStyle(fontSize: 14, color: Color(0xFFFFEDD5)),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _fmt(widget.accountsController.summary.myBalance),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Text(
                  'আমার ব্যালান্স',
                  style: TextStyle(fontSize: 13, color: Color(0xFFFFEDD5)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _chip(
                      'জমা ${_fmt(widget.accountsController.summary.myDeposits)}',
                    ),
                    _chip(
                      'খরচ ${_fmt(widget.accountsController.summary.myCost)}',
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: CircularProgressIndicator(
                    value: 0,
                    strokeWidth: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.35),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fmt(widget.accountsController.summary.myMeals),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'মোট মিল',
                      style: TextStyle(fontSize: 11, color: Color(0xFFFFEDD5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _quickActions(Mess mess) {
    final canAdd = mess.canAddEntries;
    final actions = <(IconData, String, Color, VoidCallback)>[
      (
        Icons.people_outline,
        'মেস মেম্বার',
        AppColors.primary,
        () => _pushAndRefresh(AppRoutes.messDetails, mess),
      ),
      if (canAdd) ...[
        (
          Icons.soup_kitchen_outlined,
          'মিল যুক্ত',
          const Color(0xFFEDE9FF),
          () => _pushAndRefresh(AppRoutes.addEntry, (EntryKind.meal, mess)),
        ),
        (
          Icons.payments_outlined,
          'টাকা জমা',
          const Color(0xFFD1FAE5),
          () => _pushAndRefresh(AppRoutes.addEntry, (EntryKind.deposit, mess)),
        ),
        (
          Icons.shopping_cart_outlined,
          'বাজার খরচ',
          const Color(0xFFFFE4E6),
          () => _pushAndRefresh(AppRoutes.addEntry, (EntryKind.bazar, mess)),
        ),
        (
          Icons.receipt_long_outlined,
          'অন্যান্য খরচ',
          const Color(0xFFFEF3C7),
          () => _pushAndRefresh(AppRoutes.addEntry, (EntryKind.expense, mess)),
        ),
      ],
      (
        Icons.restaurant_outlined,
        'মিল রিকুয়েস্ট',
        const Color(0xFFFFEDD5),
        () => _pushAndRefresh(AppRoutes.mealRequest, mess),
      ),
      (
        Icons.chat_bubble_outline,
        'মেস চ্যাট',
        const Color(0xFFDBEAFE),
        () => _pushAndRefresh(AppRoutes.chat, mess),
      ),
      (
        Icons.summarize_outlined,
        'মাসের হিসাব',
        const Color(0xFFEDE9FF),
        () => _pushAndRefresh(AppRoutes.report, mess),
      ),
      (
        Icons.history,
        'ইতিহাস',
        const Color(0xFFD1FAE5),
        () => _pushAndRefresh(AppRoutes.history, mess),
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final (icon, label, color, onTap) in actions)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: InkWell(
                borderRadius: BorderRadius.circular(36),
                onTap: onTap,
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        size: 24,
                        color: label == 'মেস মেম্বার'
                            ? Colors.white
                            : AppColors.textBlack,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textBlack,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _drawer(String name) {
    final mess = widget.messController.myMesses.isEmpty
        ? null
        : widget.messController.myMesses.first;
    final canAdd = mess?.canAddEntries ?? false;
    void go(String route, [Object? args]) {
      Navigator.of(context).pop();
      _pushAndRefresh(route, args ?? mess);
    }

    Widget item(
      IconData icon,
      String label,
      VoidCallback? onTap, {
      bool highlighted = false,
    }) {
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: highlighted ? const Color(0xFFFFEDD5) : Colors.transparent,
          borderRadius: const BorderRadius.horizontal(
            right: Radius.circular(28),
          ),
        ),
        child: ListTile(
          leading: Icon(
            icon,
            size: 22,
            color: highlighted
                ? AppColors.primaryDark
                : AppColors.textSecondary,
          ),
          title: Text(
            label,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          onTap: onTap,
        ),
      );
    }

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );

    return Drawer(
      backgroundColor: AppColors.background,
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              decoration: const BoxDecoration(color: Color(0xFF292524)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (height, color) in [
                        (14.0, AppColors.primaryLight),
                        (22.0, AppColors.primary),
                        (32.0, Colors.white),
                      ])
                        Container(
                          width: 8,
                          height: height,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'মেস: ${mess?.name ?? 'মিল আড্ডা'}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFFFEDD5),
                    ),
                  ),
                ],
              ),
            ),
            section('হিসাব সংক্রান্ত'),
            item(
              Icons.grid_view_rounded,
              'হোম পেজ',
              () => Navigator.of(context).pop(),
              highlighted: true,
            ),
            if (canAdd && mess != null) ...[
              item(
                Icons.payments_outlined,
                'টাকা জমা',
                () => go(AppRoutes.addEntry, (EntryKind.deposit, mess)),
              ),
              item(
                Icons.soup_kitchen_outlined,
                'মিল যুক্ত',
                () => go(AppRoutes.addEntry, (EntryKind.meal, mess)),
              ),
              item(
                Icons.shopping_cart_outlined,
                'খরচ যুক্ত',
                () => go(AppRoutes.addEntry, (EntryKind.bazar, mess)),
              ),
            ],
            if (mess != null) ...[
              item(
                Icons.restaurant_outlined,
                'মিল রিকুয়েস্ট',
                () => go(AppRoutes.mealRequest),
              ),
              item(
                Icons.calendar_month_outlined,
                'মাসের বিস্তারিত হিসাব',
                () => go(AppRoutes.detailedAccount),
              ),
              item(
                Icons.receipt_long_outlined,
                'সকল মাসের হিসাব',
                () => go(AppRoutes.history),
              ),
            ],
            section('মেস সংক্রান্ত'),
            if (mess != null) ...[
              item(
                Icons.people_outline,
                'মেস মেম্বার',
                () => go(AppRoutes.messDetails),
              ),
              item(
                Icons.settings_outlined,
                'মেস সেটিংস',
                () => go(AppRoutes.managerPanel),
              ),
              item(
                Icons.chat_bubble_outline,
                'মেস চ্যাট',
                () => go(AppRoutes.chat),
              ),
              item(
                Icons.shopping_basket_outlined,
                'বাজার ডিউটি',
                () => go(AppRoutes.duty),
              ),
              item(
                Icons.campaign_outlined,
                'নোটিশ বোর্ড',
                () => go(AppRoutes.notice),
              ),
            ],
            section('অন্যান্য'),
            item(Icons.system_update_outlined, 'আপডেট চেক করুন', () {
              Navigator.of(context).pop();
              checkForAppUpdate(context, manual: true);
            }),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _memberCards(Mess mess) {
    final accounts = widget.accountsController;
    final rows = accounts.memberBalancesList;
    final heading = accounts.hasLoadedBalances
        ? 'সকল মেম্বার (${_fmtInt(rows.length.toDouble())})'
        : 'সকল মেম্বার';
    Widget section(Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textBlack,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
    if (!accounts.hasLoadedBalances && accounts.isLoadingBalances) {
      return section(const ListSkeleton(count: 2));
    }
    if (!accounts.hasLoadedBalances && accounts.balancesErrorMessage != null) {
      return section(
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.xl,
          ),
          child: ErrorState(
            title: 'সদস্যদের হিসাব আনা যায়নি',
            message: accounts.balancesErrorMessage!,
            onRetry: _refreshAll,
          ),
        ),
      );
    }
    if (!accounts.hasLoadedBalances) {
      return section(const ListSkeleton(count: 2));
    }
    if (rows.isEmpty) {
      return section(
        const AppCard(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.xl,
          ),
          child: EmptyState(
            icon: Icons.people_outline,
            title: 'সদস্যদের হিসাব নেই',
            message: 'এই মাসে এখনো কোনো সদস্যের হিসাব পাওয়া যায়নি।',
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (accounts.balancesErrorMessage != null) ...[
          MessErrorBanner(message: accounts.balancesErrorMessage!),
          const SizedBox(height: 10),
          AppSecondaryButton(
            label: 'আবার চেষ্টা করুন',
            icon: Icons.refresh,
            onPressed: _refreshAll,
          ),
          const SizedBox(height: 12),
        ],
        Text(
          heading,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppColors.textBlack,
          ),
        ),
        const SizedBox(height: 10),
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D292524),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    UserAvatar(
                      name: row.name,
                      avatarUrl: row.avatarUrl,
                      radius: 22,
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.name.isEmpty ? 'সদস্য' : row.name,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            row.balance >= 0 ? '● পাবে' : '● দিবে',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: row.balance >= 0
                                  ? AppColors.success
                                  : AppColors.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'ব্যালান্স',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textBlack,
                          ),
                        ),
                        Text(
                          '${_fmt(row.balance)}৳',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: row.balance >= 0
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F5F3),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      _memberRow('মোট মিল', _fmt(row.meals)),
                      _memberRow('মোট জমা', '${_fmt(row.deposits)}৳'),
                      _memberRow('মোট খরচ', '${_fmt(row.cost)}৳'),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _memberRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppColors.textBlack),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _bottomNav() {
    final mess = widget.messController.myMesses.isEmpty
        ? null
        : widget.messController.myMesses.first;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                tooltip: 'হোম',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.home_rounded),
                color: AppColors.primary,
                onPressed: _goHome,
              ),
              IconButton(
                tooltip: 'ইতিহাস',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.history),
                color: AppColors.textSecondary,
                onPressed: mess == null
                    ? _reloadMess
                    : () => _pushAndRefresh(AppRoutes.history, mess),
              ),
              IconButton(
                tooltip: 'সাহায্য',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.help_outline),
                color: AppColors.textSecondary,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.help),
              ),
              IconButton(
                tooltip: 'নোটিফিকেশন',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.notifications_none),
                color: AppColors.textSecondary,
                onPressed: mess == null
                    ? _reloadMess
                    : () => _pushAndRefresh(AppRoutes.notifications, mess),
              ),
              IconButton(
                tooltip: 'প্রোফাইল',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.person_outline),
                color: AppColors.textSecondary,
                onPressed: () => _pushAndRefresh(AppRoutes.profile, mess),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
