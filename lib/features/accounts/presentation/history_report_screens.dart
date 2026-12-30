import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/live_refresh.dart';
import '../../../core/motion.dart';
import '../../../core/network_error.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';

/// Warning popup before deleting an entry. Returns true only when
/// the user taps the red confirm button.
Future<bool> confirmDeleteEntry(BuildContext context, String detail) {
  return showConfirmDialog(
    context,
    icon: Icons.delete_outline,
    iconColor: AppColors.error,
    iconBackground: AppColors.errorSoft,
    title: 'মুছে ফেলবেন?',
    detail: detail,
    warning: 'মুছে ফেললে এই হিসাব আর থাকবে না।',
    confirmLabel: 'মুছে ফেলুন',
    confirmColor: AppColors.error,
  );
}

/// Kind of one history entry, from its source table (title as
/// fallback for older/unknown rows). বাজার is its own kind, so
/// খরচ below means only অন্যান্য খরচ (expenses) — the two never
/// mix in the filter tabs.
enum _EntryKind { meal, deposit, bazar, expense, other }

_EntryKind _kindOf(AccountEntry entry) => switch (entry.table) {
  'meal_entries' => _EntryKind.meal,
  'deposits' => _EntryKind.deposit,
  'bazar_entries' => _EntryKind.bazar,
  'expenses' => _EntryKind.expense,
  _ =>
    entry.title.contains('বাজার')
        ? _EntryKind.bazar
        : entry.title.contains('জমা')
        ? _EntryKind.deposit
        : entry.title.contains('মিল')
        ? _EntryKind.meal
        : entry.title.contains('খরচ')
        ? _EntryKind.expense
        : _EntryKind.other,
};

/// Short label, icon and colours that make an entry's type
/// readable at a glance (tab, chip and icon disc all share it).
({String label, IconData icon, Color foreground, Color background}) _kindStyle(
  _EntryKind kind,
) => switch (kind) {
  _EntryKind.meal => (
    label: 'মিল',
    icon: Icons.restaurant_outlined,
    foreground: AppColors.primaryDark,
    background: AppColors.primarySoft,
  ),
  _EntryKind.deposit => (
    label: 'জমা',
    icon: Icons.savings_outlined,
    foreground: AppColors.success,
    background: const Color(0xFFE7F6EC),
  ),
  _EntryKind.bazar => (
    label: 'বাজার',
    icon: Icons.shopping_basket_outlined,
    foreground: const Color(0xFFC2410C),
    background: const Color(0xFFFFE4CC),
  ),
  _EntryKind.expense => (
    label: 'খরচ',
    icon: Icons.receipt_long_outlined,
    foreground: AppColors.error,
    background: AppColors.errorSoft,
  ),
  _EntryKind.other => (
    label: 'হিসাব',
    icon: Icons.list_alt_outlined,
    foreground: AppColors.textSecondary,
    background: AppColors.background,
  ),
};

/// History filter tabs: সব plus one per entry kind.
enum _HistoryFilter {
  all('সব', Icons.list_alt_outlined, null),
  meal('মিল', Icons.restaurant_outlined, _EntryKind.meal),
  deposit('জমা', Icons.savings_outlined, _EntryKind.deposit),
  bazar('বাজার', Icons.shopping_basket_outlined, _EntryKind.bazar),
  expense('খরচ', Icons.receipt_long_outlined, _EntryKind.expense);

  const _HistoryFilter(this.label, this.icon, this.kind);

  final String label;
  final IconData icon;
  final _EntryKind? kind;

  bool matches(AccountEntry entry) => kind == null || _kindOf(entry) == kind;
}

/// Entries of the viewed period/month (the dashboard
/// selection, steppable with the month arrows like বিস্তারিত
/// হিসাব); manager can delete (locked month rejects).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.mess,
    required this.accountsController,
    this.scrollController,
  });

  final Mess mess;
  final AccountsController accountsController;

  /// Owned by the tab shell so ইতিহাস keeps its scroll place
  /// across tab switches and a re-tap can scroll it to top.
  /// Each filter page keeps its own offset in PageStorage.
  final ScrollController? scrollController;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with WidgetsBindingObserver {
  late Future<List<AccountEntry>> _future;

  /// Selected type tab; kept while stepping months/periods so
  /// e.g. only জমা can be followed across months.
  _HistoryFilter _filter = _HistoryFilter.all;

  /// Swipe left/right moves between filter categories; the
  /// chips above stay in sync both ways.
  final PageController _pageController = PageController();

  /// Entries hidden while their undo window runs; the real delete
  /// happens after 5 seconds unless undone.
  final Set<String> _hiddenIds = {};
  final Map<String, Timer> _deleteTimers = {};
  final _live = LiveRefresher();
  String _signature = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = widget.accountsController.history(widget.mess.id);
    _trackSignature(_future);
    _live.start(_refreshSilently);
  }

  String _signatureOf(List<AccountEntry> rows) => rows
      .map(
        (e) =>
            '${e.id}|${e.amount}|${e.date}|${e.memberName}|'
            '${e.shareNames.join(',')}',
      )
      .join(';');

  /// Remember what a load returned, so the first silent
  /// tick does not treat unchanged data as new and reload
  /// (that reload unmounted the pager — see _schedulePageSync).
  void _trackSignature(Future<List<AccountEntry>> future) {
    future.then((rows) {
      if (mounted) _signature = _signatureOf(rows);
    }, onError: (_) {});
  }

  /// Entries added/edited/deleted elsewhere show here without
  /// refresh; unchanged data never rebuilds. Skipped while a
  /// delete undo window runs so hidden rows stay hidden.
  Future<void> _refreshSilently() async {
    if (_deleteTimers.isNotEmpty) return;
    final rows = await widget.accountsController.history(widget.mess.id);
    final signature = _signatureOf(rows);
    if (!mounted || signature == _signature) return;
    _signature = signature;
    setState(() => _future = Future.value(rows));
  }

  void _reload() {
    setState(() {
      _future = widget.accountsController.history(widget.mess.id);
    });
    _trackSignature(_future);
  }

  bool _pageSyncScheduled = false;

  /// Chip/page sync guard (Rayhan, 2026-12-31): a reload
  /// (silent live refresh, month step, pull refresh) swaps
  /// the body for the skeleton, unmounting the PageView;
  /// when it remounts it starts at page 0 (সব) while
  /// [_filter] still holds the tapped category, so the
  /// orange chip said মিল over the সব হিসাব mixed list.
  /// After every data build, if the pager is idle on a
  /// different page than the selected chip, jump it back —
  /// never while a swipe/chip animation is running, so
  /// gestures are never fought.
  void _schedulePageSync() {
    if (_pageSyncScheduled) return;
    _pageSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pageSyncScheduled = false;
      if (!mounted || !_pageController.hasClients) return;
      final position = _pageController.position;
      if (position.isScrollingNotifier.value) return;
      final page = _pageController.page;
      if (page == null || page.round() == _filter.index) return;
      _pageController.jumpToPage(_filter.index);
    });
  }

  /// Month arrows step the calendar month and clear any picked
  /// period, exactly like the detailed screen; forward from a
  /// closed period in the current month lands on চলমান.
  void _changeMonth(int delta) {
    if (widget.accountsController.changeMonth(delta)) _reload();
  }

  /// Month/period picker, same as the dashboard's: চলমান মাস,
  /// every accounting period (বন্ধ মাস ones included — 2-3
  /// periods can share one calendar month, so the arrows alone
  /// cannot reach each of them), then the previous calendar
  /// months. Picking a period filters history by that
  /// period_id through the shared controller selection.
  Future<void> _showPeriodPicker() async {
    final accounts = widget.accountsController;
    final periodsFuture = accounts.periods(widget.mess.id);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);

    void pick(VoidCallback select) {
      select();
      Navigator.of(context).pop();
      _reload();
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

  @override
  /// App backgrounded during the undo window: commit now,
  /// like leaving the screen. Otherwise the timer is
  /// throttled/killed with the process and the "deleted"
  /// row silently comes back on next launch.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    for (final timer in _deleteTimers.values) {
      timer.cancel();
    }
    _deleteTimers.clear();
    for (final key in _hiddenIds.toList()) {
      final parts = key.split(':');
      widget.accountsController.deleteEntryById(
        widget.mess.id,
        parts[0],
        parts[1],
      );
    }
    _hiddenIds.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _live.dispose();
    _pageController.dispose();
    // Leaving the screen commits pending deletes immediately.
    for (final timer in _deleteTimers.values) {
      timer.cancel();
    }
    for (final key in _hiddenIds) {
      final parts = key.split(':');
      widget.accountsController.deleteEntryById(
        widget.mess.id,
        parts[0],
        parts[1],
      );
    }
    super.dispose();
  }

  Future<void> _delete(AccountEntry entry) async {
    final yes = await confirmDeleteEntry(
      context,
      '${entry.title} — ${entry.isSharedExpense ? entry.shareNames.join(', ') : entry.subjectName} — ${formatAmount(entry.amount)}\nতারিখ: ${formatBanglaDateText(entry.date)}',
    );
    if (!yes || !mounted) return;
    final key = '${entry.table}:${entry.id}';
    setState(() => _hiddenIds.add(key));
    _deleteTimers[key]?.cancel();
    _deleteTimers[key] = Timer(const Duration(seconds: 5), () async {
      _deleteTimers.remove(key);
      final ok = await widget.accountsController.deleteEntry(
        widget.mess.id,
        entry,
      );
      if (!mounted) return;
      if (ok) {
        // Row is gone on the server; reload so the melted
        // card leaves the list for good.
        _hiddenIds.remove(key);
        setState(
          () => _future = widget.accountsController.history(widget.mess.id),
        );
      } else {
        setState(() => _hiddenIds.remove(key));
        showCompactSnackBar(
          context,
          message: widget.accountsController.errorMessage ?? 'মোছা যায়নি',
        );
      }
    });
    showCompactSnackBar(
      context,
      message: 'হিসাব মুছে ফেলা হয়েছে',
      actionLabel: 'ফিরিয়ে আনুন',
      duration: const Duration(seconds: 5),
      onAction: () {
        _deleteTimers[key]?.cancel();
        _deleteTimers.remove(key);
        if (mounted) setState(() => _hiddenIds.remove(key));
      },
    );
  }

  /// সব | মিল | জমা | বাজার | খরচ tabs, each with its entry
  /// count for the viewed period/month.
  Widget _filterTabs(List<AccountEntry> entries) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      child: Row(
        children: [
          for (final filter in _HistoryFilter.values) ...[
            if (filter != _HistoryFilter.all) const SizedBox(width: 8),
            _filterTab(filter, entries.where(filter.matches).length),
          ],
        ],
      ),
    );
  }

  Widget _filterTab(_HistoryFilter filter, int count) {
    final selected = _filter == filter;
    final foreground = selected ? Colors.white : AppColors.textBlack;
    return Material(
      color: selected ? AppColors.primary : AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (_filter == filter) return;
          // Select at once; onPageChanged only confirms it.
          // Waiting for the page animation left the chip on
          // the old category while the page already moved.
          setState(() => _filter = filter);
          if (animationsDisabled(context)) {
            _pageController.jumpToPage(filter.index);
          } else {
            _pageController.animateToPage(
              filter.index,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOut,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(filter.icon, size: 17, color: foreground),
              const SizedBox(width: 6),
              Text(
                filter.label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.25)
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  formatAmount(count),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One entry: type icon disc + type chip, title — member,
  /// date, and the amount with its unit (মিল count or ৳).
  Widget _entryCard(AccountEntry entry, bool isManager) {
    final kind = _kindOf(entry);
    final style = _kindStyle(kind);
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showEntryDetailSheet(
          context,
          title: '${style.label} হিসাবের বিবরণ',
          icon: style.icon,
          rows: [
            (label: 'ধরন', value: style.label),
            (label: 'বিবরণ', value: entry.title),
            (
              label: entry.isSharedExpense ? 'যোগ করেছেন' : 'নাম',
              value: entry.isSharedExpense
                  ? entry.memberName
                  : entry.subjectName,
            ),
            (
              label: kind == _EntryKind.meal ? 'মিলের পরিমাণ' : 'টাকার পরিমাণ',
              value: kind == _EntryKind.meal
                  ? '${formatAmount(entry.amount)} মিল'
                  : '${formatAmount(entry.amount)} ৳',
            ),
            if (entry.isSharedExpense) ...[
              (
                label: 'যাদের ভাগে',
                value:
                    '${entry.shareNames.join(', ')} '
                    '(${entry.shareNames.length} জনে ভাগ)',
              ),
              (
                label: 'মাথাপিছু',
                value: '${formatAmount(entry.perPersonShare)} ৳',
              ),
            ],
            if (kind == _EntryKind.meal) ...[
              (label: 'সকাল', value: formatAmount(entry.breakfast ?? 0)),
              (label: 'দুপুর', value: formatAmount(entry.lunch ?? 0)),
              (label: 'রাত', value: formatAmount(entry.dinner ?? 0)),
              (label: 'মোট মিল', value: formatAmount(entry.amount)),
            ],
            (label: 'তারিখ', value: formatBanglaDateText(entry.date)),
          ],
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: style.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(style.icon, color: style.foreground, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.isSharedExpense || entry.subjectName.isEmpty
                          ? entry.title
                          : '${entry.title} — ${entry.subjectName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textBlack,
                      ),
                    ),
                    if (entry.isSharedExpense) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${entry.shareNames.length} জনে ভাগ • '
                        'মাথাপিছু ${formatAmount(entry.perPersonShare)} ৳ • '
                        '${entry.shareNames.join(', ')}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: style.background,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            style.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: style.foreground,
                            ),
                          ),
                        ),
                        Text(
                          formatBanglaDateText(entry.date),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                kind == _EntryKind.meal
                    ? '${formatAmount(entry.amount)} মিল'
                    : '${formatAmount(entry.amount)} ৳',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textBlack,
                ),
              ),
              if (isManager)
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.error,
                  ),
                  tooltip: 'মুছে ফেলুন',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _delete(entry),
                )
              else
                const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }

  /// One swipeable category page: its own total header and
  /// list, scroll offset remembered per filter + viewed month.
  Widget _filterPage(
    _HistoryFilter filter,
    List<AccountEntry> entries,
    bool isManager,
  ) {
    final accounts = widget.accountsController;
    final visible = [
      for (final entry in entries)
        if (filter.matches(entry)) entry,
    ];
    // A single-kind tab can total its entries (মিল count
    // or ৳); সব mixes units, so it shows the count only.
    final counted = [
      for (final entry in visible)
        if (!_hiddenIds.contains('${entry.table}:${entry.id}')) entry,
    ];
    final visibleTotal = counted.fold<double>(
      0,
      (sum, entry) => sum + entry.amount,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  filter == _HistoryFilter.all
                      ? 'সব হিসাব'
                      : '${filter.label} হিসাব',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textBlack,
                  ),
                ),
              ),
              Text(
                filter == _HistoryFilter.all
                    ? '${formatAmount(counted.length)}টি'
                    : '${formatAmount(counted.length)}টি  •  '
                          'মোট ${formatAmount(visibleTotal)}'
                          '${filter.kind == _EntryKind.meal ? ' মিল' : ' ৳'}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LogoRingRefreshIndicator(
            onRefresh: () async {
              final f = widget.accountsController.history(widget.mess.id);
              setState(() => _future = f);
              _trackSignature(f);
              await f;
            },
            child: visible.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
                        child: Text(
                          entries.isEmpty
                              ? 'এই মাসে কোনো হিসাব নেই'
                              : 'এই মাসে কোনো ${filter.label} হিসাব নেই',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    // Per-view scroll position: stepping months
                    // or switching tabs must not inherit the
                    // previous view's offset; coming back to a
                    // category restores where it was left.
                    key: PageStorageKey(
                      'history-${accounts.viewFullLabel}-${filter.name}',
                    ),
                    // The shell's controller drives the visible
                    // page so re-tapping ইতিহাস scrolls to top.
                    controller: filter == _filter
                        ? widget.scrollController
                        : null,
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final entry = visible[index];
                      return JellyDelete(
                        key: ValueKey('jelly-${entry.table}:${entry.id}'),
                        gone: _hiddenIds.contains('${entry.table}:${entry.id}'),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _entryCard(entry, isManager),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.canAddEntries;
    final accounts = widget.accountsController;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('হিসাবের ইতিহাস'),
            // Tapping the viewed month/period label opens the
            // picker (চলমান + every বন্ধ মাস + আগের মাস).
            InkWell(
              onTap: _showPeriodPicker,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      accounts.viewFullLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'মাস বেছে নিন',
            onPressed: _showPeriodPicker,
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'আগের মাস',
            onPressed: () => _changeMonth(-1),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'পরের মাস',
            onPressed: accounts.isCurrentMonth ? null : () => _changeMonth(1),
          ),
        ],
      ),
      body: FutureBuilder<List<AccountEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: ListSkeleton(),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'হিসাব আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: _reload,
                ),
              ),
            );
          }
          final entries = snapshot.data ?? const <AccountEntry>[];
          _schedulePageSync();
          final counted = entries
              .where((e) => !_hiddenIds.contains('${e.table}:${e.id}'))
              .toList();
          return Column(
            children: [
              _filterTabs(counted),
              Expanded(
                child: PageView.builder(
                  // Reloads (live refresh, month step) swap the
                  // body for the skeleton and unmount this
                  // PageView; without a storage key it remounted
                  // at page 0 (সব) while the selected chip stayed
                  // on e.g. মিল — chip and page out of sync
                  // (Rayhan, 2026-12-31). The key lets keepPage
                  // restore the selected category page.
                  key: const PageStorageKey('history-filter-pages'),
                  controller: _pageController,
                  itemCount: _HistoryFilter.values.length,
                  onPageChanged: (index) =>
                      setState(() => _filter = _HistoryFilter.values[index]),
                  itemBuilder: (context, index) => _filterPage(
                    _HistoryFilter.values[index],
                    entries,
                    isManager,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Monthly per-member report with copy-as-text (CSV-style) export.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.mess,
    required this.accountsController,
  });

  final Mess mess;
  final AccountsController accountsController;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late Future<List<MemberBalance>> _future;
  final _live = LiveRefresher();
  String _signature = '';

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.memberBalances(widget.mess.id);
    _live.start(_refreshSilently);
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  /// Balances stay latest while the report is open.
  Future<void> _refreshSilently() async {
    final rows = await widget.accountsController.memberBalances(widget.mess.id);
    final signature = rows
        .map((r) => '${r.userId}|${r.meals}|${r.deposits}|${r.balance}')
        .join(';');
    if (!mounted || signature == _signature) return;
    _signature = signature;
    setState(() => _future = Future.value(rows));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'মাসিক রিপোর্ট — ${widget.accountsController.viewFullLabel}',
        ),
      ),
      body: FutureBuilder<List<MemberBalance>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: ListSkeleton(),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'রিপোর্ট আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: () => setState(() {
                    _future = widget.accountsController.memberBalances(
                      widget.mess.id,
                    );
                  }),
                ),
              ),
            );
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) {
            return const Center(child: Text('এই মাসে কোনো হিসাব নেই'));
          }
          // PDF + copy stay sticky at the bottom while the
          // member list scrolls above them.
          return Column(
            children: [
              Expanded(
                child: LogoRingRefreshIndicator(
                  onRefresh: () async {
                    final f = widget.accountsController.memberBalances(
                      widget.mess.id,
                    );
                    setState(() => _future = f);
                    await f;
                  },
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(18),
                    children: [
                      _ReportSummaryHeader(rows: rows),
                      const SizedBox(height: 14),
                      for (final row in rows) _ReportMemberCard(row: row),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.picture_as_pdf),
                          label: const Text('PDF রিপোর্ট'),
                          onPressed: () => shareMonthlyPdf(
                            widget.mess,
                            rows,
                            closedAt: widget
                                .accountsController
                                .selectedPeriod
                                ?.closedAt,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.copy),
                          label: const Text('রিপোর্ট কপি করুন'),
                          onPressed: () async {
                            final text = [
                              '${widget.mess.name} — মাসিক রিপোর্ট',
                              for (final row in rows)
                                '${row.name}, মিল ${formatAmount(row.meals)}, '
                                    'জমা ${formatAmount(row.deposits)}, '
                                    'খরচ ${formatAmount(row.cost)}, '
                                    'ব্যালেন্স ${formatAmount(row.balance)}',
                            ].join('\n');
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              showCompactSnackBar(
                                context,
                                message: 'রিপোর্ট কপি হয়েছে',
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Orange summary header for the monthly report, totalled
/// from the same per-member rows shown below it: মোট মিল,
/// মোট জমা, মোট খরচ, plus how much is পাবে vs দেবে overall.
class _ReportSummaryHeader extends StatelessWidget {
  const _ReportSummaryHeader({required this.rows});

  final List<MemberBalance> rows;

  @override
  Widget build(BuildContext context) {
    double total(double Function(MemberBalance row) pick) =>
        rows.fold(0, (sum, row) => sum + pick(row));
    final totalMeals = total((row) => row.meals);
    final totalDeposits = total((row) => row.deposits);
    final totalCost = total((row) => row.cost);
    final totalDue = total((row) => row.balance > 0 ? row.balance : 0);
    final totalOwed = total((row) => row.balance < 0 ? -row.balance : 0);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'সারসংক্ষেপ',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${formatAmount(rows.length)} জন সদস্য',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _summaryStat('মোট মিল', formatAmount(totalMeals)),
              const SizedBox(width: 10),
              _summaryStat('মোট জমা', '${formatAmount(totalDeposits)} ৳'),
              const SizedBox(width: 10),
              _summaryStat('মোট খরচ', '${formatAmount(totalCost)} ৳'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _balancePill(
                icon: Icons.arrow_circle_up_outlined,
                label: 'মোট পাবে ${formatAmount(totalDue)} ৳',
                foreground: AppColors.success,
                background: const Color(0xFFE7F6EC),
              ),
              _balancePill(
                icon: Icons.arrow_circle_down_outlined,
                label: 'মোট দেবে ${formatAmount(totalOwed)} ৳',
                foreground: AppColors.error,
                background: AppColors.errorSoft,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryStat(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// পাবে/দেবে pill: green when the mess owes the member,
/// red when the member still owes, neutral when settled.
Widget _balancePill({
  required IconData icon,
  required String label,
  required Color foreground,
  required Color background,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: foreground),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: foreground,
            ),
          ),
        ),
      ],
    ),
  );
}

/// One member in the monthly report: avatar (photo or initial),
/// name + role, a clear পাবে/দেবে pill, and মিল | জমা | খরচ
/// columns on a cream inset.
class _ReportMemberCard extends StatelessWidget {
  const _ReportMemberCard({required this.row});

  final MemberBalance row;

  @override
  Widget build(BuildContext context) {
    final name = row.name.trim().isEmpty ? 'সদস্য' : row.name.trim();
    final settled = row.balance == 0;
    final due = row.balance > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => showEntryDetailSheet(
            context,
            title: '$name-এর হিসাব',
            icon: Icons.person_outline,
            rows: [
              (label: 'নাম', value: name),
              (
                label: 'ভূমিকা',
                value: row.role == 'manager' ? 'ম্যানেজার' : 'সদস্য',
              ),
              (label: 'মোট মিল', value: formatAmount(row.meals)),
              (label: 'মোট জমা', value: '${formatAmount(row.deposits)} ৳'),
              (label: 'মোট খরচ', value: '${formatAmount(row.cost)} ৳'),
              (
                label: settled
                    ? 'ব্যালেন্স'
                    : due
                    ? 'পাবে'
                    : 'দেবে',
                value: settled
                    ? 'হিসাব মিলেছে'
                    : '${formatAmount(due ? row.balance : -row.balance)} ৳',
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    UserAvatar(
                      name: name,
                      avatarUrl: row.avatarUrl,
                      radius: 24,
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
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textBlack,
                            ),
                          ),
                          Text(
                            row.role == 'manager' ? 'ম্যানেজার' : 'সদস্য',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _balancePill(
                      icon: settled
                          ? Icons.check_circle_outline
                          : due
                          ? Icons.arrow_circle_up_outlined
                          : Icons.arrow_circle_down_outlined,
                      label: settled
                          ? 'হিসাব মিলেছে'
                          : due
                          ? 'পাবে ${formatAmount(row.balance)} ৳'
                          : 'দেবে ${formatAmount(-row.balance)} ৳',
                      foreground: settled
                          ? AppColors.primaryDark
                          : due
                          ? AppColors.success
                          : AppColors.error,
                      background: settled
                          ? AppColors.primarySoft
                          : due
                          ? const Color(0xFFE7F6EC)
                          : AppColors.errorSoft,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      _memberStat('মিল', formatAmount(row.meals)),
                      _statDivider(),
                      _memberStat('জমা', '${formatAmount(row.deposits)} ৳'),
                      _statDivider(),
                      _memberStat('খরচ', '${formatAmount(row.cost)} ৳'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _memberStat(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statDivider() {
    return Container(width: 1, height: 34, color: AppColors.border);
  }
}

/// Shared by মাসিক রিপোর্ট and বিস্তারিত হিসাব PDF buttons.
///
/// The pdf package cannot shape complex Bengali text (মিল renders
/// as মলি), so each page is drawn with Flutter's Canvas/TextPainter
/// — which shapes Hind Siliguri correctly — rendered to a PNG and
/// embedded into the PDF as a full-page image.
Future<void> shareMonthlyPdf(
  Mess mess,
  List<MemberBalance> rows, {
  DateTime? closedAt,
}) async {
  final doc = pw.Document();
  for (final pageRows in _reportPages(rows)) {
    final png = await renderMonthlyReportPng(
      mess,
      pageRows,
      closedAt: closedAt,
    );
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Image(
          pw.MemoryImage(png),
          fit: pw.BoxFit.fill,
          width: PdfPageFormat.a4.width,
          height: PdfPageFormat.a4.height,
        ),
      ),
    );
  }
  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: 'mil-adda-report.pdf',
  );
}

/// Rows that fit on one A4 page under the header.
const int _rowsPerPage = 17;

List<List<MemberBalance>> _reportPages(List<MemberBalance> rows) {
  if (rows.isEmpty) return [const []];
  return [
    for (var i = 0; i < rows.length; i += _rowsPerPage)
      rows.sublist(
        i,
        i + _rowsPerPage > rows.length ? rows.length : i + _rowsPerPage,
      ),
  ];
}

/// Draws one report page at 3x A4 logical size and returns PNG
/// bytes. Exposed for tests so the shaping can be verified.
Future<Uint8List> renderMonthlyReportPng(
  Mess mess,
  List<MemberBalance> rows, {
  DateTime? closedAt,
}) async {
  const pageW = 595.0;
  const pageH = 842.0;
  const scale = 3.0;
  const margin = 40.0;
  const contentW = pageW - margin * 2;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);

  // Page background.
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, pageW, pageH),
    Paint()..color = AppColors.card,
  );
  // Orange accent bar at the top.
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, pageW, 8),
    Paint()..color = AppColors.primary,
  );

  void drawText(
    String text, {
    required double x,
    required double y,
    required double width,
    double fontSize = 13,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    TextAlign align = TextAlign.left,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'HindSiliguri',
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: width);
    final dx = switch (align) {
      TextAlign.right => x + width - painter.width,
      TextAlign.center => x + (width - painter.width) / 2,
      _ => x,
    };
    painter.paint(canvas, Offset(dx, y));
  }

  // Logo: chevron symbol, same as the app logo.
  canvas.save();
  canvas.translate(margin, 30);
  const MilAddaChevronPainter().paint(canvas, const Size(52, 52));
  canvas.restore();

  drawText(
    'মিল আড্ডা',
    x: margin + 58,
    y: 38,
    width: contentW - 58,
    fontSize: 30,
    weight: FontWeight.w700,
  );
  drawText(
    '${mess.name} — মাসিক রিপোর্ট',
    x: margin,
    y: 92,
    width: contentW,
    fontSize: 16,
    weight: FontWeight.w600,
    color: AppColors.primaryDark,
  );

  if (closedAt != null) {
    drawText(
      'মাস বন্ধ হয়েছে: ${formatBanglaDateTime(closedAt)}',
      x: margin,
      y: 116,
      width: contentW,
      fontSize: 13,
      weight: FontWeight.w600,
      color: AppColors.textPrimary,
    );
  }

  // Table.
  final tableTop = closedAt != null ? 148.0 : 132.0;
  const headerH = 36.0;
  const rowH = 34.0;
  const colFractions = [0.24, 0.12, 0.18, 0.18, 0.28];
  final colX = <double>[];
  var cx = margin;
  for (final f in colFractions) {
    colX.add(cx);
    cx += contentW * f;
  }
  final tableH = headerH + rowH * (rows.isEmpty ? 1 : rows.length);

  // Header background.
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTWH(margin, tableTop, contentW, headerH),
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
    ),
    Paint()..color = const Color(0xFFFFF1E6),
  );
  // Alternating row backgrounds.
  for (var i = 0; i < rows.length; i++) {
    if (i.isOdd) {
      canvas.drawRect(
        Rect.fromLTWH(margin, tableTop + headerH + rowH * i, contentW, rowH),
        Paint()..color = AppColors.background,
      );
    }
  }

  const headers = ['সদস্য', 'মিল', 'জমা', 'খরচ', 'ব্যালেন্স'];
  for (var c = 0; c < headers.length; c++) {
    drawText(
      headers[c],
      x: colX[c] + 10,
      y: tableTop + 7,
      width: contentW * colFractions[c] - 20,
      fontSize: 13,
      weight: FontWeight.w700,
      align: c == 0 ? TextAlign.left : TextAlign.right,
    );
  }

  if (rows.isEmpty) {
    drawText(
      'এই মাসে কোনো হিসাব নেই',
      x: margin,
      y: tableTop + headerH + 8,
      width: contentW,
      fontSize: 13,
      align: TextAlign.center,
    );
  }
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final y = tableTop + headerH + rowH * i + 7;
    final cells = [
      row.name.isEmpty ? 'সদস্য' : row.name,
      formatAmount(row.meals),
      formatAmount(row.deposits),
      formatAmount(row.cost),
      row.balance >= 0
          ? 'পাবে ${formatAmount(row.balance)}'
          : 'দেবে ${formatAmount(-row.balance)}',
    ];
    for (var c = 0; c < cells.length; c++) {
      drawText(
        cells[c],
        x: colX[c] + 10,
        y: y,
        width: contentW * colFractions[c] - 20,
        fontSize: 13,
        weight: c == 0 || c == 4 ? FontWeight.w600 : FontWeight.w400,
        color: c == 4
            ? (row.balance >= 0 ? AppColors.success : AppColors.error)
            : AppColors.textPrimary,
        align: c == 0 ? TextAlign.left : TextAlign.right,
      );
    }
  }

  // Table border and grid lines.
  final borderPaint = Paint()
    ..color = AppColors.border
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(margin, tableTop, contentW, tableH),
      const Radius.circular(10),
    ),
    borderPaint,
  );
  for (var c = 1; c < colX.length; c++) {
    canvas.drawLine(
      Offset(colX[c], tableTop),
      Offset(colX[c], tableTop + tableH),
      borderPaint,
    );
  }
  final rowCount = rows.isEmpty ? 1 : rows.length;
  for (var i = 0; i <= rowCount; i++) {
    final y = tableTop + headerH + rowH * i;
    canvas.drawLine(
      Offset(margin, y),
      Offset(margin + contentW, y),
      borderPaint,
    );
  }

  drawText(
    'হিসাব সহজ, মেস নিশ্চিন্ত',
    x: margin,
    y: pageH - 56,
    width: contentW,
    fontSize: 12,
    color: AppColors.textSecondary,
    align: TextAlign.center,
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (pageW * scale).round(),
    (pageH * scale).round(),
  );
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  return byteData!.buffer.asUint8List();
}
