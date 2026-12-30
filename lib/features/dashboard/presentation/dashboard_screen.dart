import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/app_update.dart';
import '../../../core/live_refresh.dart';
import '../../../core/motion.dart';
import '../../../core/unread_counts.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/domain/accounts.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_action_button.dart';
import '../../mess/presentation/mess_controller.dart';
import '../../mess/presentation/mess_error_banner.dart';
import '../../accounts/presentation/history_report_screens.dart';
import '../../auth/presentation/profile_screen.dart';
import '../../community/presentation/community_screens.dart';
import 'bazar_duty_banner.dart';

/// Dashboard in the approved design (2026-12-27): profile header,
/// month pill, pastel summary cards, gradient "আমার হিসাব" card,
/// quick actions and bottom navigation.
///
/// Figures show 0 until the meal/bazar/deposit steps land;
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
  /// Light soft shadow for home cards (summary, member
  /// cards): just enough to lift them off the cream
  /// background, never heavy.
  static const List<BoxShadow> _softCardShadow = [
    BoxShadow(color: Color(0x1A292524), blurRadius: 18, offset: Offset(0, 6)),
  ];

  bool _refreshing = false;

  /// Latest data always: summary, balances, members, duty
  /// banner and badges refresh silently while home is open.
  final _live = LiveRefresher();
  final ScrollController _scrollController = ScrollController();
  String? _lastMessId;

  /// Bottom tabs (normal equal-size bar): 0 হোম, 1 ইতিহাস,
  /// 2 সাহায্য, 3 নোটিফিকেশন, 4 প্রোফাইল. Visited tabs stay
  /// alive in an IndexedStack, so scroll place and screen
  /// state (e.g. the ইতিহাস filter) survive switching away
  /// and back; re-tapping the current tab scrolls it to top.
  int _tab = 0;
  final Set<int> _visitedTabs = {0};
  final ScrollController _historyScrollController = ScrollController();
  final ScrollController _helpScrollController = ScrollController();
  final ScrollController _notificationsScrollController = ScrollController();
  final ScrollController _profileScrollController = ScrollController();

  List<ScrollController> get _tabScrollControllers => [
    _scrollController,
    _historyScrollController,
    _helpScrollController,
    _notificationsScrollController,
    _profileScrollController,
  ];

  /// Meaningful numeric badges only (never a bare dot):
  /// unread chat messages on the header chat button, unread
  /// notifications on its tab, pending approvals on হোম.
  int _unreadChat = 0;
  int _unreadNotifications = 0;

  Future<void> _refreshAll({bool silent = false}) async {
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
      await widget.messController.loadMyMesses(claim: !silent);
      final messes = widget.messController.myMesses;
      if (messes.isNotEmpty) {
        await _loadDashboardData(messes.first.id);
        // Badges load behind the figures, never blocking them.
        _loadBadges(messes.first.id);
      }
    } finally {
      _refreshing = false;
    }
  }

  /// Summary, balances and members in parallel: sequential
  /// loads tripled the offline skeleton time (user report
  /// 2026-12-28). Each load records its own error state, so
  /// one failing section never blocks the others.
  Future<void> _loadDashboardData(String messId) => Future.wait([
    widget.accountsController.loadSummary(messId),
    widget.accountsController.loadMemberBalances(messId),
    widget.messController.loadMembers(messId),
    widget.accountsController.loadTodayBazarDuties(messId),
  ]);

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
    _live.dispose();
    WidgetsBinding.instance.removeObserver(this);
    widget.messController.removeListener(_onMessChanged);
    _scrollController.dispose();
    _historyScrollController.dispose();
    _helpScrollController.dispose();
    _notificationsScrollController.dispose();
    _profileScrollController.dispose();
    super.dispose();
  }

  /// Counts unread chat / notifications from the feed rows
  /// newer than this phone's last-seen markers. Chat rows
  /// feed the chat button badge only, so one message never
  /// badges two places. First sight starts the markers at
  /// now instead of badging the whole old history.
  Future<void> _loadBadges(String messId) async {
    try {
      final rows = await widget.accountsController.notificationsForBadge(
        messId,
      );
      final myId = widget.authController.currentUser?.id;
      final chatSeen = await UnreadCounts.chatLastSeen(messId);
      final notificationsSeen = await UnreadCounts.notificationsLastSeen(
        messId,
      );
      if (chatSeen == null) await UnreadCounts.markChatSeen(messId);
      if (notificationsSeen == null) {
        await UnreadCounts.markNotificationsSeen(messId);
      }
      if (!mounted) return;
      // Own rows never badge (sender excluded by actor_id).
      // If my id is not known yet (session still restoring),
      // count nothing rather than badge my own messages;
      // the next silent refresh recounts with the id known.
      setState(() {
        _unreadChat = myId == null
            ? 0
            : UnreadCounts.countNewerThan(
                rows
                    .where((r) => r.kind == 'chat_message' && r.actorId != myId)
                    .map((r) => r.createdAt),
                chatSeen,
              );
        _unreadNotifications = _tab == 3 || myId == null
            ? 0
            : UnreadCounts.countNewerThan(
                rows
                    .where((r) => r.kind != 'chat_message' && r.actorId != myId)
                    .map((r) => r.createdAt),
                notificationsSeen,
              );
      });
    } catch (_) {
      // Badges are decoration; a failed count keeps the old one.
    }
  }

  void _scrollTabToTop(int index) {
    final controller = _tabScrollControllers[index];
    if (!controller.hasClients) return;
    if (animationsDisabled(context)) {
      controller.jumpTo(0);
    } else {
      controller.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  void _selectTab(int index) {
    if (index == _tab) {
      // Re-tap: back to the top (হোম also refreshes).
      _scrollTabToTop(index);
      if (index == 0) _refreshAll();
      return;
    }
    setState(() {
      _tab = index;
      _visitedTabs.add(index);
      if (index == 3) _unreadNotifications = 0;
    });
    if (index == 3) {
      final mess = widget.messController.myMesses.isEmpty
          ? null
          : widget.messController.myMesses.first;
      if (mess != null) UnreadCounts.markNotificationsSeen(mess.id);
    }
    if (index == 0) _refreshAll();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.messController.addListener(_onMessChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshAll());
    _live.start(
      () => _refreshAll(silent: true),
      interval: const Duration(seconds: 6),
    );
  }

  void _reloadMess() => widget.messController.loadMyMesses();

  String get _monthLabel => widget.accountsController.viewLabel;

  @override
  Widget build(BuildContext context) {
    final user = widget.authController.currentUser;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'সদস্য';

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(0);
      },
      child: Scaffold(
        drawer: ListenableBuilder(
          listenable: widget.messController,
          builder: (context, _) => _drawer(name),
        ),
        body: IndexedStack(
          index: _tab,
          children: [
            _homeTab(name),
            _visitedTabs.contains(1) ? _historyTab() : const SizedBox.shrink(),
            _visitedTabs.contains(2)
                ? HelpScreen(scrollController: _helpScrollController)
                : const SizedBox.shrink(),
            _visitedTabs.contains(3)
                ? _notificationsTab()
                : const SizedBox.shrink(),
            _visitedTabs.contains(4) ? _profileTab() : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: widget.messController,
          builder: (context, _) => _bottomNav(),
        ),
      ),
    );
  }

  Widget _homeTab(String name) {
    return SafeArea(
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

          if (mess != null) {
            // Header + month row stay fixed; pull-to-refresh
            // moves only the content below the month row,
            // logo ring in the gap (Rayhan, 2026-12-30).
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    children: [
                      _header(name, mess),
                      if (controller.isOfflineCached ||
                          widget.accountsController.isShowingCached) ...[
                        const SizedBox(height: 12),
                        const OfflineBanner(),
                      ],
                      const SizedBox(height: 12),
                      if (mess.myRole == MessRole.manager &&
                          controller.pendingMembers.isNotEmpty) ...[
                        Material(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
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
                      if (widget
                          .accountsController
                          .todayBazarDuties
                          .isNotEmpty) ...[
                        BazarDutyBanner(
                          duties: widget.accountsController.todayBazarDuties,
                          currentUserId: widget.authController.currentUser?.id,
                          onTap: () => _pushAndRefresh(AppRoutes.duty, mess),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _monthRow(mess),
                    ],
                  ),
                ),
                Expanded(
                  child: LogoRingRefreshIndicator(
                    onRefresh: _refreshAll,
                    child: ListView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      children: [
                        const Text(
                          'কুইক অ্যাকশন',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textBlack,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _quickActions(mess),
                        const SizedBox(height: 14),
                        _summarySection(mess),
                        const SizedBox(height: 14),
                        _memberCards(mess),
                        if (controller.errorMessage != null) ...[
                          const SizedBox(height: AppSpacing.lg),
                          MessErrorBanner(message: controller.errorMessage!),
                          const SizedBox(height: AppSpacing.md),
                          AppSecondaryButton(
                            label: 'আবার চেষ্টা করুন',
                            icon: Icons.refresh,
                            onPressed: _refreshAll,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return LogoRingRefreshIndicator(
            onRefresh: _refreshAll,
            child: ListView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.pixels(1200),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                _header(name, mess),
                if (controller.isOfflineCached ||
                    widget.accountsController.isShowingCached) ...[
                  const SizedBox(height: 12),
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
                      title: controller.errorMessage!.contains('ইন্টারনেট')
                          ? 'ইন্টারনেট সংযোগ নেই'
                          : 'তথ্য আনা যায়নি',
                      message: controller.errorMessage!,
                      onRetry: _refreshAll,
                      secondaryLabel: 'সর্বশেষ ডিটেইলস',
                      onSecondary: () async {
                        final shown = await controller.showLastCachedDetails();
                        if (!context.mounted) return;
                        if (shown) {
                          final cachedMess = controller.myMesses.first;
                          await _loadDashboardData(cachedMess.id);
                        } else {
                          showCompactSnackBar(
                            context,
                            message: 'আগের কোনো তথ্য সংরক্ষিত নেই',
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
                  if (widget
                      .accountsController
                      .todayBazarDuties
                      .isNotEmpty) ...[
                    BazarDutyBanner(
                      duties: widget.accountsController.todayBazarDuties,
                      currentUserId: widget.authController.currentUser?.id,
                      onTap: () => _pushAndRefresh(AppRoutes.duty, mess),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _monthRow(mess),
                  const SizedBox(height: 14),
                  const Text(
                    'কুইক অ্যাকশন',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _quickActions(mess),
                  const SizedBox(height: 14),
                  _summarySection(mess),
                  const SizedBox(height: 14),
                  _memberCards(mess),
                ],
                if (controller.errorMessage != null && mess != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  MessErrorBanner(message: controller.errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSecondaryButton(
                        label: 'আবার চেষ্টা করুন',
                        icon: Icons.refresh,
                        onPressed: _refreshAll,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      AppSecondaryButton(
                        label: 'সর্বশেষ ডিটেইলস',
                        icon: Icons.history,
                        onPressed: () async {
                          final shown = await controller
                              .showLastCachedDetails();
                          if (!context.mounted) return;
                          if (shown) {
                            final cachedMess = controller.myMesses.first;
                            await _loadDashboardData(cachedMess.id);
                          } else {
                            showCompactSnackBar(
                              context,
                              message: 'আগের কোনো তথ্য সংরক্ষিত নেই',
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Mess? get _currentMess => widget.messController.myMesses.isEmpty
      ? null
      : widget.messController.myMesses.first;

  Widget _tabPlaceholder(String message) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
        ),
      ),
    );
  }

  Widget _historyTab() {
    final mess = _currentMess;
    if (mess == null) {
      return _tabPlaceholder('মেসে যোগ দিলে হিসাবের ইতিহাস এখানে দেখা যাবে।');
    }
    return HistoryScreen(
      key: ValueKey('history-${mess.id}'),
      mess: mess,
      accountsController: widget.accountsController,
      scrollController: _historyScrollController,
    );
  }

  Widget _notificationsTab() {
    final mess = _currentMess;
    if (mess == null) {
      return _tabPlaceholder('মেসে যোগ দিলে নোটিফিকেশন এখানে দেখা যাবে।');
    }
    return NotificationsScreen(
      key: ValueKey('notifications-${mess.id}'),
      mess: mess,
      accountsController: widget.accountsController,
      scrollController: _notificationsScrollController,
    );
  }

  Widget _profileTab() {
    return ProfileScreen(
      authController: widget.authController,
      mess: _currentMess,
      scrollController: _profileScrollController,
    );
  }

  Widget _header(String name, Mess? mess) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Builder(
          builder: (context) => _iconBox(
            Icons.menu,
            onTap: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textBlack,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                mess?.myRole?.labelBn ?? 'মিল আড্ডা',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
        _chatButton(mess),
        const SizedBox(width: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectTab(4),
          child: Container(
            width: _headerButtonSize,
            height: _headerButtonSize,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_headerButtonRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(_headerButtonRadius),
              child: UserAvatar(
                name: name,
                avatarUrl: widget.authController.currentUser?.avatarUrl,
                radius: _headerButtonSize / 2,
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Every home header button shares one height, corner
  /// radius and icon size; only the chat button is wider,
  /// because it carries its চ্যাট label.
  static const double _headerButtonSize = 44;
  static const double _headerButtonRadius = 14;
  static const double _headerIconSize = 20;

  Widget _iconBox(IconData icon, {required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(_headerButtonRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_headerButtonRadius),
        onTap: onTap,
        child: Container(
          width: _headerButtonSize,
          height: _headerButtonSize,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_headerButtonRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(
            icon,
            size: _headerIconSize,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  /// Numeric badge (never a bare dot); hidden at zero.
  /// Small round circle, chat capped at 9+.
  Widget _countBadge(int count, {bool capAtNine = false}) =>
      CountBadge(count: count, capAtNine: capAtNine);

  /// Header chat entry, spelled out so nobody has to guess
  /// the bubble: icon + চ্যাট label + unread count, cream and
  /// orange like the rest of home.
  Widget _chatButton(Mess? mess) {
    return Material(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(_headerButtonRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_headerButtonRadius),
        onTap: mess == null
            ? _reloadMess
            : () async {
                await UnreadCounts.markChatSeen(mess.id);
                if (mounted) setState(() => _unreadChat = 0);
                await _pushAndRefresh(AppRoutes.chat, mess);
                // Everything seen in chat stays read: re-mark
                // after returning (the chat screen's dispose
                // write can land after the refresh recount,
                // which brought the badge back).
                await UnreadCounts.markChatSeen(mess.id);
                if (mounted) setState(() => _unreadChat = 0);
              },
        child: Container(
          height: _headerButtonSize,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_headerButtonRadius),
            border: Border.all(color: AppColors.primaryLight),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                size: _headerIconSize,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: 6),
              const Text(
                'চ্যাট',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              if (_unreadChat > 0) ...[
                const SizedBox(width: 6),
                _countBadge(_unreadChat, capAtNine: true),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Reloads only the figures after the viewed month/period
  /// changes from the picker (summary + member balances).
  Future<void> _reloadAccounts(Mess mess) async {
    await widget.accountsController.loadSummary(mess.id);
    await widget.accountsController.loadMemberBalances(mess.id);
  }

  /// Month/period picker: চলমান মাস, every accounting period
  /// (বন্ধ মাস ones included — they can share this calendar
  /// month, so the arrows alone cannot reach them), then the
  /// previous calendar months.
  Future<void> _showMonthPeriodPicker(Mess mess) async {
    final accounts = widget.accountsController;
    final periodsFuture = accounts.periods(mess.id);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);

    Future<void> pick(VoidCallback select) async {
      select();
      Navigator.of(context).pop();
      await _reloadAccounts(mess);
    }

    Widget tile({
      required IconData icon,
      required String title,
      String? subtitle,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: AppColors.primaryDark, size: 21),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textBlack,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle,
                style: const TextStyle(color: AppColors.textBlack),
              ),
        trailing: selected
            ? const Icon(Icons.check_circle, color: AppColors.primary)
            : null,
        onTap: onTap,
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: instantSheetAnimationStyle(context),
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Text(
                  'মাস বেছে নিন',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textBlack,
                  ),
                ),
              ),
              tile(
                icon: Icons.calendar_month,
                title: 'চলমান মাস',
                subtitle: formatBanglaMonth(currentMonth),
                selected:
                    !accounts.hasSelectedPeriod && accounts.isCurrentMonth,
                onTap: () => pick(() => accounts.selectMonth(currentMonth)),
              ),
              FutureBuilder<List<AccountingPeriod>>(
                future: periodsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const ListTile(
                      leading: SizedBox(
                        width: 42,
                        height: 42,
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                      title: Text('বন্ধ মাসের তালিকা আনা হচ্ছে…'),
                    );
                  }
                  if (snapshot.hasError) {
                    return ListTile(
                      leading: const Icon(
                        Icons.error_outline,
                        color: AppColors.error,
                      ),
                      title: const Text('বন্ধ মাসের তালিকা আনা যায়নি'),
                      subtitle: Text(
                        snapshot.error is AccountsFailure
                            ? (snapshot.error! as AccountsFailure).message
                            : 'আবার চেষ্টা করুন।',
                      ),
                    );
                  }
                  final periods = snapshot.data ?? const [];
                  return Column(
                    children: [
                      for (final period in periods.where((p) => p.isClosed))
                        tile(
                          icon: period.isClosed
                              ? Icons.lock_outline
                              : Icons.play_circle_outline,
                          title: AccountsController.periodLabel(period),
                          selected: accounts.selectedPeriod?.id == period.id,
                          onTap: () =>
                              pick(() => accounts.selectPeriod(period)),
                        ),
                    ],
                  );
                },
              ),
              for (var i = 1; i <= 6; i++)
                () {
                  final month = DateTime(now.year, now.month - i);
                  return tile(
                    icon: Icons.history,
                    title: formatBanglaMonth(month),
                    subtitle: 'আগের মাস',
                    selected:
                        !accounts.hasSelectedPeriod &&
                        accounts.selectedMonth == month,
                    onTap: () => pick(() => accounts.selectMonth(month)),
                  );
                }(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthRow(Mess mess) {
    final accounts = widget.accountsController;
    final isCurrent = accounts.isCurrentMonth;
    final isClosedPeriod = accounts.selectedPeriod?.isClosed ?? false;
    return Row(
      children: [
        // No FittedBox here: the pill keeps its natural size so
        // the month label stays big and readable. The short
        // label (month name only / বন্ধ মাস / চলমান মাস) is what
        // makes room; বিস্তারিত হিসাব below absorbs any squeeze.
        Material(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            // Whole pill opens the month/period picker.
            onTap: () => _showMonthPeriodPicker(mess),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _monthLabel,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  // Plain white dropdown arrow, no circle.
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 20,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isCurrent
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFFFF1E6),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.circle,
                size: 7,
                color: isCurrent ? AppColors.success : AppColors.primaryDark,
              ),
              const SizedBox(width: 4),
              Text(
                isClosedPeriod
                    ? 'বন্ধ মাস'
                    : isCurrent
                    ? 'চলমান'
                    : 'আগের মাস',
                maxLines: 1,
                style: TextStyle(
                  color: isCurrent ? AppColors.success : AppColors.primaryDark,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        // বিস্তারিত হিসাব takes whatever width is left and
        // shrinks (never overflows) on narrow screens.
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _pushAndRefresh(AppRoutes.detailedAccount, mess),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'বিস্তারিত হিসাব →',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Dark floating tooltip explaining one summary figure, with the
  /// মিল আড্ডা chevron mini logo.
  void _showFormula(String text) {
    showCompactSnackBar(context, message: text);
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
        boxShadow: _softCardShadow,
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
            padding: const EdgeInsets.all(16),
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
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: const Icon(
                                  Icons.shield_outlined,
                                  color: Colors.white,
                                  size: 15,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  mess.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textBlack,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => _showFormula(
                              'মেস ব্যালেন্স = মোট জমা − মোট খরচ',
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${formatAmount(summary.messBalance)}৳',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textBlack,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'মেস ব্যালেন্স',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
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
                        width: 92,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(20),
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
                                size: 17,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${formatAmount(summary.mealRate)}৳',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textBlack,
                                  height: 1.1,
                                ),
                              ),
                            ),
                            const Text(
                              'মিল রেট',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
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
                          formatAmount(summary.totalMeals),
                          'মোট মিল',
                        ),
                      ),
                      Container(width: 1, height: 28, color: AppColors.border),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _showFormula('মিল খরচ = মোট বাজার'),
                          child: _stat(
                            Icons.shopping_cart_outlined,
                            const Color(0xFFFFE4E6),
                            '${formatAmount(summary.totalBazar)}৳',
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
                        '${formatAmount(summary.totalBazar)}৳',
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showFormula(
                          'অন্যান্য খরচ = বিদ্যুৎ, গ্যাস, ওয়াইফাই ইত্যাদি',
                        ),
                        child: _labelAmount(
                          'অন্যান্য খরচ',
                          '${formatAmount(summary.totalExpenses)}৳',
                          alignCenter: true,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _labelAmount(
                        'মোট খরচ',
                        '${formatAmount(totalCost)}৳',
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
                          '${formatAmount(summary.totalDeposits)}৳',
                        ),
                      ),
                    ),
                    Expanded(
                      child: _labelAmount(
                        '↑ মোট খরচ',
                        '${formatAmount(totalCost)}৳',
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
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 17),
        ),
        const SizedBox(width: 10),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textBlack,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textBlack,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _labelAmount(
    String label,
    String value, {
    bool alignEnd = false,
    bool alignCenter = false,
  }) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : alignCenter
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textBlack,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _myAccountCard() {
    return GestureDetector(
      onTap: () => _showFormula('আমার ব্যালেন্স = আমার জমা − আমার খরচ'),
      child: _myAccountCardBody(),
    );
  }

  Widget _myAccountCardBody() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(24),
        // Soft orange glow under the gradient card, kept light.
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 6),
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
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFFFEDD5),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${formatAmount(widget.accountsController.summary.myBalance)}৳',
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'আমার ব্যালেন্স',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFFFEDD5),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _chip(
                      'জমা ${formatAmount(widget.accountsController.summary.myDeposits)}',
                    ),
                    _chip(
                      'খরচ ${formatAmount(widget.accountsController.summary.myCost)}',
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(
                    value: 0,
                    strokeWidth: 5,
                    backgroundColor: Colors.white.withValues(alpha: 0.35),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatAmount(widget.accountsController.summary.myMeals),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'মোট মিল',
                      style: TextStyle(fontSize: 10, color: Color(0xFFFFEDD5)),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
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
          // বাজার হয় ডিউটি দিয়ে: approve হলে টাকা খরচে যোগ হয়,
          // তাই সরাসরি বাজার খরচ যোগের বদলে ডিউটি assign.
          () => _pushAndRefresh(AppRoutes.duty, mess),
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
      (Icons.history, 'ইতিহাস', const Color(0xFFD1FAE5), () => _selectTab(1)),
    ];
    // Every action gets the same cell width, circle and icon
    // size, and a one-line label, so the row reads as one set.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (icon, label, color, onTap) in actions)
            SizedBox(
              width: 66,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x14292524),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Icon(
                          icon,
                          size: 22,
                          color: label == 'মেস মেম্বার'
                              ? Colors.white
                              : AppColors.textBlack,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textBlack,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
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
              decoration: const BoxDecoration(
                // Cream/orange header (not black): soft orange
                // wash, orange bottom edge, black text.
                color: Color(0xFFFFEDD5),
                border: Border(
                  bottom: BorderSide(color: AppColors.primaryLight),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppLogo(size: 56),
                  const SizedBox(height: 16),
                  Text(
                    'মেস: ${mess?.name ?? 'মিল আড্ডা'}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                    ),
                  ),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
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
                () => go(AppRoutes.addEntry, (EntryKind.expense, mess)),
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
        ? 'সকল মেম্বার (${formatAmount(rows.length.toDouble())})'
        : 'সকল মেম্বার';
    Widget section(Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textBlack,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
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
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColors.textBlack,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: _softCardShadow,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    UserAvatar(
                      name: row.name,
                      avatarUrl: row.avatarUrl,
                      radius: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.name.isEmpty ? 'সদস্য' : row.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textBlack,
                              height: 1.15,
                            ),
                          ),
                          Text(
                            row.balance >= 0 ? '● পাবে' : '● দেবে',
                            style: TextStyle(
                              fontSize: 11,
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
                          'ব্যালেন্স',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textBlack,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatAmount(row.balance)}৳',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F5F3),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _memberRow('মোট মিল', formatAmount(row.meals)),
                      _memberRow('মোট জমা', '${formatAmount(row.deposits)}৳'),
                      _memberRow('মোট খরচ', '${formatAmount(row.cost)}৳'),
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
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textBlack,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
            ),
          ),
        ],
      ),
    );
  }

  /// Normal bottom tab bar (Rayhan, 2026-12-30): every tab
  /// the same size, icon + label, nothing grows or shrinks.
  /// The selected tab sits on an orange glow pill that slides
  /// smoothly left/right to the tapped tab. Badges carry real
  /// counts, never a bare dot.
  Widget _bottomNav() {
    final pendingApprovals =
        widget.messController.pendingMembers.length +
        widget.messController.pendingMealRequests.length;
    final tabs = <(IconData, String, int)>[
      (Icons.home_rounded, 'হোম', pendingApprovals),
      (Icons.history, 'ইতিহাস', 0),
      (Icons.help_outline, 'সাহায্য', 0),
      (Icons.notifications_none, 'নোটিফিকেশন', _unreadNotifications),
      (Icons.person_outline, 'প্রোফাইল', 0),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          // Slot width comes from the bar's own inner width
          // (after the outer 14px margin and the container's
          // 6px padding + border), the exact width the tab
          // Row divides into equal Expanded slots — so the
          // pill and the tabs share one geometry and the pill
          // always rests centred on the selected tab.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slot = constraints.maxWidth / tabs.length;
              return SizedBox(
                height: 54,
                child: Stack(
                  // The glow shadow must paint past the pill
                  // box; the default hard clip cut it off
                  // unevenly and made the pill look offset.
                  clipBehavior: Clip.none,
                  children: [
                    // Orange glow pill sliding under the tabs.
                    // AnimatedPositioned retargets from wherever
                    // it currently is and ignores rebuilds that
                    // keep the same target, so the frequent
                    // ListenableBuilder rebuilds (live refresh,
                    // badges) can never restart or strand it
                    // between slots.
                    AnimatedPositioned(
                      duration: durationOrZero(
                        context,
                        const Duration(milliseconds: 380),
                      ),
                      curve: Curves.easeOutCubic,
                      // 1px inset (was 3): the longest label
                      // নোটিফিকেশন is wider than a slot-6 pill,
                      // so its white ends spilled onto the cream
                      // bar and looked cut off (Rayhan,
                      // 2026-12-31). A slot-2 pill plus the
                      // label padding below keeps every label
                      // fully inside the glow.
                      left: _tab * slot + 1,
                      width: slot - 2,
                      top: 2,
                      bottom: 2,
                      child: DecoratedBox(
                        key: const ValueKey('nav-glow-pill'),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.primaryDark],
                          ),
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.45),
                              blurRadius: 14,
                              spreadRadius: 1,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(
                            child: _navTab(
                              i,
                              tabs[i].$1,
                              tabs[i].$2,
                              tabs[i].$3,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _navTab(int index, IconData icon, String label, int badge) {
    final selected = _tab == index;
    // Icon/label colour cross-fades on the same clock as the
    // sliding pill, so text never sits white-on-cream (or
    // grey-on-orange) while the glow is still travelling.
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: selected ? Colors.white : AppColors.textSecondary),
      duration: durationOrZero(context, const Duration(milliseconds: 380)),
      curve: Curves.easeOutCubic,
      builder: (context, color, _) => Semantics(
        button: true,
        selected: selected,
        label: badge > 0 ? '$label, $badgeটি নতুন' : label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            // No white splash/highlight shadow on tap: the
            // sliding orange glow is the only tap feedback.
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            onTap: () => _selectTab(index),
            child: SizedBox(
              height: 54,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(icon, size: 22, color: color),
                      if (badge > 0)
                        Positioned(
                          top: -7,
                          right: -10,
                          child: _countBadge(badge),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  // 5px each side: label box is slot-10, the
                  // pill slot-2, so even a scaled-down label
                  // keeps 4px of orange on both sides and
                  // never crosses the pill edge.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
