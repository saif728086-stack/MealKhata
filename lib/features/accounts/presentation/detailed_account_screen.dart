import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/live_refresh.dart';
import '../../../core/network_error.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';
import 'add_entry_screen.dart';
import 'history_report_screens.dart';

String _bnNum(num value) {
  const digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
  return value.toString().split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : digits[i];
  }).join();
}

String _dateBn(DateTime d) => formatBanglaDate(d);

/// বিস্তারিত হিসাব: this month's meals, deposits, bazar and
/// other expenses in pill tabs (Mess Manager layout, our theme).
class DetailedAccountScreen extends StatefulWidget {
  const DetailedAccountScreen({
    super.key,
    required this.mess,
    required this.accountsController,
    required this.messController,
  });

  final Mess mess;
  final AccountsController accountsController;
  final MessController messController;

  @override
  State<DetailedAccountScreen> createState() => _DetailedAccountScreenState();
}

class _DetailedAccountScreenState extends State<DetailedAccountScreen>
    with WidgetsBindingObserver {
  int _tab = 0;

  /// Entries hidden while their undo window runs (table:id).
  final Set<String> _hiddenIds = {};
  final Map<String, Timer> _deleteTimers = {};
  final _live = LiveRefresher();
  String _signature = '';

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

  late Future<DetailedMonth> _future;

  static const _tabs = [
    'মিলের তালিকা',
    'জমা টাকার তালিকা',
    'মিলের খরচ',
    'একক অন্যান্য খরচ',
    'যৌথ অন্যান্য খরচ',
  ];

  bool get _canEdit => widget.mess.canAddEntries;

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.detailedMonth(widget.mess.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.messController.loadMembers(widget.mess.id);
    });
    WidgetsBinding.instance.addObserver(this);
    _live.start(_refreshSilently);
  }

  /// Entries/members changed elsewhere appear here without
  /// refresh; skipped during a delete undo window.
  Future<void> _refreshSilently() async {
    if (_deleteTimers.isNotEmpty) return;
    final month = await widget.accountsController.detailedMonth(widget.mess.id);
    await widget.messController.loadMembers(widget.mess.id);
    final signature = [
      for (final e in month.meals) 'm${e.id}|${e.quantity}',
      for (final e in month.deposits) 'd${e.id}|${e.amount}',
      for (final e in month.bazars) 'b${e.id}|${e.amount}',
      for (final e in month.expenses) 'x${e.id}|${e.amount}',
    ].join(';');
    if (!mounted || signature == _signature) return;
    _signature = signature;
    setState(() => _future = Future.value(month));
  }

  void _reload() {
    setState(() {
      _future = widget.accountsController.detailedMonth(widget.mess.id);
    });
  }

  Future<void> _addEntry(EntryKind kind) async {
    await Navigator.of(context)
        .pushNamed(AppRoutes.addEntry, arguments: (kind, widget.mess));
    if (mounted) _reload();
  }

  Future<void> _sharePdf() async {
    final rows = await widget.accountsController.memberBalances(widget.mess.id);
    await shareMonthlyPdf(
      widget.mess,
      rows,
      closedAt: widget.accountsController.selectedPeriod?.closedAt,
    );
  }

  Future<void> _editAmount(String table, String id, double current) async {
    final controller = TextEditingController(text: formatAmount(current));
    final amount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('পরিমাণ বদলান'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'টাকার পরিমাণ'),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textBlack,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('বাতিল'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.pop(context, double.tryParse(controller.text)),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('সেভ করুন'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (amount == null || amount <= 0) return;
    final ok = await widget.accountsController.updateEntryAmount(
      widget.mess.id,
      table,
      id,
      amount,
    );
    if (!mounted) return;
    if (ok) {
      _reload();
    } else {
      _snack(widget.accountsController.errorMessage ?? 'সেভ হয়নি');
    }
  }

  Future<void> _delete(String table, String id, String label) async {
    final yes = await confirmDeleteEntry(context, label);
    if (!yes || !mounted) return;
    final key = '$table:$id';
    setState(() => _hiddenIds.add(key));
    _deleteTimers[key]?.cancel();
    _deleteTimers[key] = Timer(const Duration(seconds: 5), () async {
      _deleteTimers.remove(key);
      final ok = await widget.accountsController.deleteEntryById(
        widget.mess.id,
        table,
        id,
      );
      if (!mounted) return;
      if (ok) {
        _hiddenIds.remove(key);
        _reload();
      } else {
        setState(() => _hiddenIds.remove(key));
        _snack(widget.accountsController.errorMessage ?? 'মোছা যায়নি');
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

  void _snack(String text) {
    showCompactSnackBar(context, message: text);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.accountsController.selectedMonth;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  _backBox(context),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.accountsController.hasSelectedPeriod
                          ? widget.accountsController.viewFullLabel
                          : '${formatBanglaMonth(selected)} মাসের হিসাব',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textBlack,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    tooltip: 'আগের মাস',
                    onPressed: () {
                      if (widget.accountsController.changeMonth(-1)) {
                        _reload();
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    tooltip: 'পরের মাস',
                    onPressed: widget.accountsController.isCurrentMonth
                        ? null
                        : () {
                            if (widget.accountsController.changeMonth(1)) {
                              _reload();
                            }
                          },
                  ),
                  _pdfButton(),
                ],
              ),
            ),
            _tabBar(),
            ListenableBuilder(
              listenable: widget.accountsController,
              builder: (context, _) =>
                  widget.accountsController.detailedFromCache
                  ? const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: OfflineBanner(),
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: FutureBuilder<DetailedMonth>(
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
                  // Deleted rows stay in the list while the
                  // jelly melt runs (and regrow on undo).
                  final data = snapshot.data ?? const DetailedMonth();
                  return switch (_tab) {
                    0 => _mealTable(data),
                    1 => _depositList(data),
                    2 => _bazarList(data),
                    3 => _expenseList(data, single: true),
                    _ => _expenseList(data, single: false),
                  };
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _backBox(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).maybePop(),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.arrow_back, color: AppColors.textBlack),
        ),
      ),
    );
  }

  Widget _pdfButton() {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _sharePdf,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PDF',
                style: TextStyle(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              Icon(
                Icons.download_outlined,
                size: 16,
                color: AppColors.primaryDark,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Material(
                color: _tab == i ? AppColors.primary : Colors.white,
                borderRadius: BorderRadius.circular(28),
                child: InkWell(
                  borderRadius: BorderRadius.circular(28),
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: _tab == i ? AppColors.primary : AppColors.border,
                      ),
                      boxShadow: _tab == i
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(
                                  alpha: 0.35,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      _tabs[i],
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _tab == i ? Colors.white : AppColors.textBlack,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _empty(IconData icon, String text, EntryKind? addKind) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: AppColors.primaryDark),
            ),
            const SizedBox(height: 18),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.textBlack,
              ),
            ),
            if (addKind != null && _canEdit) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _addEntry(addKind),
                  child: const Text('যুক্ত করুন'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---- মিলের তালিকা table ----

  Widget _mealTable(DetailedMonth data) {
    if (data.meals.isEmpty) {
      return _empty(
        Icons.soup_kitchen_outlined,
        'এই মাসে কোনো মিল উঠানো হয়নি',
        EntryKind.meal,
      );
    }
    final members = <String, String>{};
    for (final member in widget.messController.members) {
      if (member.id.isNotEmpty) members[member.id] = member.name;
    }
    for (final meal in data.meals) {
      members.putIfAbsent(meal.userId, () => meal.name);
    }
    final memberIds = members.keys.toList();
    final dates = <String, DateTime>{};
    for (final meal in data.meals) {
      dates[_dateBn(meal.date)] = meal.date;
    }
    final sortedDates = dates.values.toList()..sort((a, b) => b.compareTo(a));

    MealDayEntry? entryFor(DateTime date, String userId) {
      MealDayEntry? found;
      for (final meal in data.meals) {
        if (meal.userId == userId &&
            meal.date.year == date.year &&
            meal.date.month == date.month &&
            meal.date.day == date.day) {
          found = meal;
        }
      }
      return found;
    }

    Widget cell(Widget child, {bool header = false}) {
      return Container(
        width: 148,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: header ? AppColors.primarySoft : Colors.white,
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
    }

    Text head(String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        color: AppColors.textBlack,
      ),
    );

    Future<void> openMealAdd(
      DateTime date,
      String? memberId, {
      MealDayEntry? editMeal,
    }) async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddEntryScreen(
            kind: EntryKind.meal,
            mess: widget.mess,
            accountsController: widget.accountsController,
            messController: widget.messController,
            initialDate: date,
            initialMemberId: memberId,
            // Filled cell pencil = edit: prefill the existing
            // সকাল/দুপুর/রাত values, never zeros. The সর্বমোট
            // cell (id '') is not a real entry, so no edit.
            editMealEntryId: (editMeal != null && editMeal.id.isNotEmpty)
                ? editMeal.id
                : null,
            initialMealValues: (editMeal != null && editMeal.id.isNotEmpty)
                ? [editMeal.breakfast, editMeal.lunch, editMeal.dinner]
                : null,
          ),
        ),
      );
      if (mounted) _reload();
    }

    Widget mealCell(MealDayEntry? meal, DateTime date, {String? memberId}) {
      if (meal == null) {
        // Empty cell (e.g. saif hasan has no meal that date):
        // same edit pencil as filled cells, tap opens meal add
        // for that date with that member selected, so the meal
        // can be added right from here.
        final empty = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '—',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textBlack),
            ),
            if (_canEdit)
              const SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: AppColors.primaryDark,
                ),
              ),
          ],
        );
        if (!_canEdit) return empty;
        return InkWell(onTap: () => openMealAdd(date, memberId), child: empty);
      }
      return InkWell(
        onTap: () => showEntryDetailSheet(
          context,
          title: meal.name.isEmpty ? 'মিলের বিবরণ' : '${meal.name}-এর মিল',
          icon: Icons.restaurant_outlined,
          rows: [
            if (meal.name.isNotEmpty) (label: 'নাম', value: meal.name),
            (label: 'তারিখ', value: _dateBn(date)),
            (label: 'সকালের মিল', value: formatAmount(meal.breakfast)),
            (label: 'দুপুরের মিল', value: formatAmount(meal.lunch)),
            (label: 'রাতের মিল', value: formatAmount(meal.dinner)),
            (label: 'মোট মিল', value: formatAmount(meal.total)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('সকাল : ${formatAmount(meal.breakfast)}'),
            Text('দুপুর: ${formatAmount(meal.lunch)}'),
            Text('রাত: ${formatAmount(meal.dinner)}'),
            Text(
              'মোট :${formatAmount(meal.total)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (_canEdit)
              InkWell(
                onTap: () => openMealAdd(date, memberId, editMeal: meal),
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  cell(head('তারিখ'), header: true),
                  cell(head('সর্বমোট মিল'), header: true),
                  for (final id in memberIds)
                    cell(
                      head(members[id]!.isEmpty ? 'সদস্য' : members[id]!),
                      header: true,
                    ),
                ],
              ),
            ),
            for (final date in sortedDates)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cell(
                      Text(
                        formatBanglaDayMonth(date),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    cell(
                      mealCell(
                        MealDayEntry(
                          id: '',
                          userId: '',
                          name: '',
                          date: date,
                          breakfast: data.meals
                              .where((m) => _sameDay(m.date, date))
                              .fold(0, (s, m) => s + m.breakfast),
                          lunch: data.meals
                              .where((m) => _sameDay(m.date, date))
                              .fold(0, (s, m) => s + m.lunch),
                          dinner: data.meals
                              .where((m) => _sameDay(m.date, date))
                              .fold(0, (s, m) => s + m.dinner),
                          quantity: data.meals
                              .where((m) => _sameDay(m.date, date))
                              .fold(0, (s, m) => s + m.total),
                        ),
                        date,
                      ),
                    ),
                    for (final id in memberIds)
                      cell(mealCell(entryFor(date, id), date, memberId: id)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ---- cards ----

  Widget _dateCircle(DateTime date) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.primary, width: 2),
        color: AppColors.primarySoft,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            _bnNum(date.day),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
              height: 1,
            ),
          ),
          Text(
            banglaMonthShortName(date),
            style: const TextStyle(fontSize: 12, color: AppColors.textBlack),
          ),
        ],
      ),
    );
  }

  Widget _card({
    required String jellyKey,
    required DateTime date,
    required List<Widget> lines,
    required VoidCallback onTap,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
    VoidCallback? onEye,
  }) {
    return JellyDelete(
      key: ValueKey('jelly-$jellyKey'),
      gone: _hiddenIds.contains(jellyKey),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.08),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dateCircle(date),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: lines,
                    ),
                  ),
                  if (_canEdit || onEye != null)
                    Column(
                      children: [
                        if (_canEdit && onEdit != null)
                          IconButton(
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: AppColors.primaryDark,
                            ),
                            onPressed: onEdit,
                          ),
                        if (onEye != null)
                          IconButton(
                            icon: const Icon(
                              Icons.visibility_outlined,
                              color: AppColors.primaryDark,
                            ),
                            onPressed: onEye,
                          ),
                        if (_canEdit && onDelete != null)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                            ),
                            onPressed: onDelete,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Text _line(String text, {bool bold = false}) => Text(
    text,
    style: TextStyle(
      fontSize: 15,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
      color: AppColors.textBlack,
    ),
  );

  Widget _depositList(DetailedMonth data) {
    if (data.deposits.isEmpty) {
      return _empty(
        Icons.savings_outlined,
        'কোনো জমা টাকা উঠানো হয়নি',
        EntryKind.deposit,
      );
    }
    return ListView(
      key: const PageStorageKey('detailed-deposits'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final entry in data.deposits)
          _card(
            jellyKey: 'deposits:${entry.id}',
            date: entry.date,
            lines: [
              _line('নাম: ${entry.name}', bold: true),
              _line('টাকার পরিমাণ: ${formatAmount(entry.amount)}'),
              _line('তারিখ: ${_dateBn(entry.date)}'),
              if (entry.note != null && entry.note!.isNotEmpty)
                _line(entry.note!),
            ],
            onTap: () => showEntryDetailSheet(
              context,
              title: 'জমা টাকার বিবরণ',
              icon: Icons.savings_outlined,
              rows: [
                (label: 'নাম', value: entry.name),
                (
                  label: 'টাকার পরিমাণ',
                  value: '${formatAmount(entry.amount)} ৳',
                ),
                (label: 'তারিখ', value: _dateBn(entry.date)),
                (label: 'নোট', value: entry.note ?? ''),
              ],
            ),
            onEdit: () => _editAmount('deposits', entry.id, entry.amount),
            onDelete: () => _delete(
              'deposits',
              entry.id,
              '${entry.name}-এর জমা — ${formatAmount(entry.amount)} টাকা\nতারিখ: ${_dateBn(entry.date)}',
            ),
          ),
      ],
    );
  }

  Widget _bazarList(DetailedMonth data) {
    if (data.bazars.isEmpty) {
      return _empty(
        Icons.shopping_cart_outlined,
        'কোনো মিলের খরচ উঠানো হয়নি',
        EntryKind.bazar,
      );
    }
    return ListView(
      key: const PageStorageKey('detailed-bazar'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final entry in data.bazars)
          _card(
            jellyKey: 'bazar_entries:${entry.id}',
            date: entry.date,
            lines: [
              _line('খরচের পরিমাণ: ${formatAmount(entry.amount)}', bold: true),
              _line('বাজার তালিকা: ${entry.note ?? '—'}'),
              _line('বাজারকারী: ${entry.buyerName}'),
              _line('তারিখ: ${_dateBn(entry.date)}'),
            ],
            onTap: () => showEntryDetailSheet(
              context,
              title: 'বাজারের বিবরণ',
              icon: Icons.shopping_basket_outlined,
              rows: [
                (
                  label: 'খরচের পরিমাণ',
                  value: '${formatAmount(entry.amount)} ৳',
                ),
                (label: 'বাজার তালিকা', value: entry.note ?? ''),
                (label: 'বাজারকারী', value: entry.buyerName),
                (label: 'তারিখ', value: _dateBn(entry.date)),
              ],
            ),
            onEdit: () => _editAmount('bazar_entries', entry.id, entry.amount),
            onDelete: () => _delete(
              'bazar_entries',
              entry.id,
              'বাজার — ${formatAmount(entry.amount)} টাকা (${entry.buyerName})\nতারিখ: ${_dateBn(entry.date)}',
            ),
          ),
      ],
    );
  }

  Widget _expenseList(DetailedMonth data, {required bool single}) {
    final rows = data.expenses.where((e) => e.isSingle == single).toList();
    if (rows.isEmpty) {
      return _empty(
        Icons.receipt_long_outlined,
        'কোনো অন্যান্য খরচ উঠানো হয়নি',
        EntryKind.expense,
      );
    }
    final memberCount = widget.messController.members.length;
    return ListView(
      key: const PageStorageKey('detailed-expense'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        for (final entry in rows)
          _card(
            jellyKey: 'expenses:${entry.id}',
            date: entry.date,
            lines: [
              _line('সর্বমোট খরচ: ${formatAmount(entry.amount)}', bold: true),
              _line('খরচের বিবরণ: ${entry.category}'),
              _line('তারিখ: ${_dateBn(entry.date)}'),
              _line(
                single
                    ? '${entry.shareNames.isEmpty ? 'সদস্য' : entry.shareNames.first}-এর নামে উঠেছে'
                    : '${_bnNum(entry.shareUserIds.isEmpty ? memberCount : entry.shareUserIds.length)} জন মেম্বারের মধ্যে ভাগ হয়েছে',
                bold: true,
              ),
            ],
            onTap: () => showEntryDetailSheet(
              context,
              title: single ? 'একক খরচের বিবরণ' : 'যৌথ খরচের বিবরণ',
              icon: Icons.receipt_long_outlined,
              rows: [
                (
                  label: 'সর্বমোট খরচ',
                  value: '${formatAmount(entry.amount)} ৳',
                ),
                (label: 'খরচের বিবরণ', value: entry.category),
                (label: 'তারিখ', value: _dateBn(entry.date)),
                (
                  label: single ? 'কার নামে উঠেছে' : 'যাদের মধ্যে ভাগ হয়েছে',
                  value: entry.shareNames.isEmpty
                      ? 'সব সদস্য'
                      : entry.shareNames.join(', '),
                ),
                if (!single)
                  (
                    label: 'জনপ্রতি ভাগ',
                    value:
                        '${formatAmount(entry.amount / (entry.shareUserIds.isEmpty ? (memberCount == 0 ? 1 : memberCount) : entry.shareUserIds.length))} ৳',
                  ),
              ],
            ),
            onEdit: () => _editAmount('expenses', entry.id, entry.amount),
            onDelete: () => _delete(
              'expenses',
              entry.id,
              '${entry.category} — ${formatAmount(entry.amount)} টাকা\nতারিখ: ${_dateBn(entry.date)}',
            ),
            onEye: single
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('যাদের মধ্যে ভাগ হয়েছে'),
                      content: Text(
                        entry.shareNames.isEmpty
                            ? 'সব সদস্য'
                            : entry.shareNames.join('\n'),
                      ),
                      actions: [
                        FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('ঠিক আছে'),
                        ),
                      ],
                    ),
                  ),
          ),
      ],
    );
  }
}
