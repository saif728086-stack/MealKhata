import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/live_refresh.dart';
import '../../../core/motion.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';

enum EntryKind { meal, bazar, deposit, expense }

extension EntryKindLabel on EntryKind {
  String get title => switch (this) {
    EntryKind.meal => 'মিল যুক্ত',
    EntryKind.bazar => 'খরচ যুক্ত',
    EntryKind.deposit => 'টাকা জমা',
    EntryKind.expense => 'খরচ যুক্ত',
  };
  bool get needsMember => this == EntryKind.deposit;
}

/// Entry form matching the Mess Manager layout in cream/orange:
/// back box + title, pill tabs for bazar/expense, peach info banner,
/// label-above white fields, date field, member dropdown sheet.
class AddEntryScreen extends StatefulWidget {
  const AddEntryScreen({
    super.key,
    required this.kind,
    required this.mess,
    required this.accountsController,
    required this.messController,
    this.initialDate,
    this.initialMemberId,
    this.editMealEntryId,
    this.initialMealValues,
  });

  final EntryKind kind;
  final Mess mess;
  final AccountsController accountsController;
  final MessController messController;
  final DateTime? initialDate;

  /// Meal add opened from one member's empty table cell:
  /// start scoped to that member.
  final String? initialMemberId;

  /// Editing an existing meal entry (pencil on a filled table
  /// cell): the entry id, and its current
  /// [সকাল, দুপুর, রাত] values to prefill — never zeros.
  final String? editMealEntryId;
  final List<double>? initialMealValues;

  @override
  State<AddEntryScreen> createState() => _AddEntryScreenState();
}

class _AddEntryScreenState extends State<AddEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  final _expenseNoteController = TextEditingController();
  // বাজার সরাসরি যোগ হয় না — ডিউটি approve হলে টাকা খরচে
  // যোগ হয়। তাই bazar kind এলে অন্যান্য খরচ form খোলে, আর
  // বাজার tab চাপলে বাজার ডিউটি assign screen-এ যায়।
  late EntryKind _kind = widget.kind == EntryKind.bazar
      ? EntryKind.expense
      : widget.kind;
  late DateTime _date = widget.initialDate ?? DateTime.now();
  late final DateTime _initialDate = _date;
  String? _memberId;
  String? _buyerId;
  bool _depositAsBuyer = false;
  final Set<String> _shareIds = {};
  bool _sharesTouched = false;
  final Map<String, List<double>> _meals = {};

  /// Members whose meal for [_date] is already saved: their
  /// steppers lock (meal add is once per date, edit from
  /// বিস্তারিত হিসাব instead).
  Set<String> _alreadyMealIds = const {};

  /// null = সকল মেম্বারের মিল যুক্ত; otherwise only that member.
  late String? _mealScopeId = widget.initialMemberId;

  /// Clear duplicate-meal message shown inline (not the generic
  /// failure text) when the picked date already has meals.
  String? _mealDuplicateMessage;

  static const String mealAlreadyMessage =
      'এই তারিখের মিল ইতোমধ্যে তোলা হয়েছে। একদিনে দুইবার '
      'মিল যোগ হবে না — বদলাতে মাসের বিস্তারিত হিসাব থেকে '
      'এডিট করুন।';
  static const _mealLabels = ['সকাল', 'দুপুর', 'রাত'];

  /// Validation stays quiet until the user actually types:
  /// after আরও যোগ করুন the cleared amount must not instantly
  /// show সঠিক পরিমাণ দিন on a fresh form (user report
  /// 2026-12-28). Typing in the amount field (or a submit
  /// attempt) turns interaction validation back on.
  AutovalidateMode _autovalidateMode = AutovalidateMode.onUserInteraction;

  bool get _isMealEdit => widget.editMealEntryId != null;
  final _live = LiveRefresher();

  /// The member being edited is not locked even though their
  /// meal for the date already exists — that is the point.
  bool _mealLocked(String memberId) =>
      _alreadyMealIds.contains(memberId) &&
      !(_isMealEdit && memberId == widget.initialMemberId);

  @override
  void initState() {
    super.initState();
    final values = widget.initialMealValues;
    final memberId = widget.initialMemberId;
    if (_isMealEdit && values != null && memberId != null) {
      _meals[memberId] = [
        values.isNotEmpty ? values[0] : 0,
        values.length > 1 ? values[1] : 0,
        values.length > 2 ? values[2] : 0,
      ];
    }
    for (final controller in [
      _amountController,
      _noteController,
      _expenseNoteController,
    ]) {
      controller.addListener(_onFieldChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.messController.loadMembers(widget.mess.id);
      _loadAlreadyMeals();
    });
    // Member list + already-taken meal locks stay latest;
    // typed form values are never touched.
    _live.start(() async {
      if (widget.accountsController.isSaving) return;
      await widget.messController.loadMembers(widget.mess.id);
      await _loadAlreadyMeals();
    });
  }

  Future<void> _loadAlreadyMeals() async {
    if (_kind != EntryKind.meal) return;
    final ids = await widget.accountsController.mealUserIdsOnDate(
      widget.mess.id,
      _date,
    );
    // Live poll re-checks every few seconds; only rebuild
    // when the lock set really changed (no flash).
    if (mounted &&
        (ids.length != _alreadyMealIds.length ||
            !ids.containsAll(_alreadyMealIds))) {
      setState(() => _alreadyMealIds = ids);
    }
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  /// Anything typed/picked but not saved yet.
  bool get _isDirty =>
      _amountController.text.trim().isNotEmpty ||
      _noteController.text.trim().isNotEmpty ||
      _expenseNoteController.text.trim().isNotEmpty ||
      _memberId != null ||
      _depositAsBuyer ||
      _sharesTouched ||
      _meals.values.any((parts) => parts.any((v) => v > 0)) ||
      _date.year != _initialDate.year ||
      _date.month != _initialDate.month ||
      _date.day != _initialDate.day;

  /// Why the submit button is disabled, or null when it can save.
  String? get _disabledReason {
    if (widget.accountsController.isSaving) return 'সেভ হচ্ছে...';
    if (_kind == EntryKind.meal) {
      final anyMeal = _meals.entries.any(
        (e) => !_mealLocked(e.key) && e.value.any((v) => v > 0),
      );
      return anyMeal ? null : 'অন্তত একজনের মিল বসিয়ে তারপর যোগ করুন';
    }
    // অন্যান্য খরচে কাউকে সিলেক্ট না করলে submit হবে না:
    // খালি share server-এ সবার মধ্যে ভাগ হয়ে যেত।
    if (_kind == EntryKind.expense && _shareIds.isEmpty) {
      return 'কমপক্ষে একজন সদস্য সিলেক্ট করুন';
    }
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (amount <= 0) return 'পরিমাণ দিন';
    if (_kind == EntryKind.deposit && _memberId == null) {
      return 'মেম্বারের নাম সিলেক্ট করুন';
    }
    return null;
  }

  @override
  void dispose() {
    _live.dispose();
    _amountController.dispose();
    _noteController.dispose();
    _expenseNoteController.dispose();
    super.dispose();
  }

  String? get _note =>
      _noteController.text.trim().isEmpty ? null : _noteController.text.trim();

  void _reset() {
    // Suppress validation first, then clear + reset the form
    // state so no stale error survives into the fresh form.
    _autovalidateMode = AutovalidateMode.disabled;
    _amountController.clear();
    _noteController.clear();
    _expenseNoteController.clear();
    _meals.clear();
    _depositAsBuyer = false;
    setState(() {});
    // Reset after the disabled-autovalidate frame lands, else
    // reset() re-validates the cleared amount and the error
    // flashes back on the fresh form.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _formKey.currentState?.reset();
    });
  }

  void _onAmountChanged(String _) {
    setState(() {
      _autovalidateMode = AutovalidateMode.onUserInteraction;
    });
  }

  Future<void> _showSuccess() async {
    final again = await showAppDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: AppColors.success,
                  size: 40,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'হিসাব যোগ হয়েছে',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textBlack,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'সবার dashboard-এ নতুন হিসাব দেখা যাবে।',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textBlack,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textBlack,
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: AppColors.border),
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'আরো যোগ করুন',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'ড্যাশবোর্ডে যান',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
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
      ),
    );
    if (!mounted) return;
    if (again == true) {
      _reset();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _submit() async {
    final controller = widget.accountsController;
    final messId = widget.mess.id;
    final members = widget.messController.members;
    bool ok;
    if (_kind == EntryKind.meal && _isMealEdit) {
      final values = _meals[widget.initialMemberId] ?? const [0, 0, 0];
      if (values.every((v) => v == 0)) {
        showCompactSnackBar(context, message: 'অন্তত একবেলার মিল বসান');
        return;
      }
      ok = await controller.updateMealEntry(
        messId,
        entryId: widget.editMealEntryId!,
        breakfast: values[0],
        lunch: values[1],
        dinner: values[2],
      );
      if (!mounted) return;
      if (ok) {
        showCompactSnackBar(context, message: 'মিল সেভ হয়েছে');
        Navigator.of(context).pop();
      } else if (controller.errorMessage != null) {
        showCompactSnackBar(context, message: controller.errorMessage!);
      }
      return;
    }
    if (_kind == EntryKind.meal) {
      // Re-check who already has this date's meal right before
      // saving: the screen may have loaded before another save,
      // and a stale list used to hit the server unique index
      // and surface as a generic failure.
      await _loadAlreadyMeals();
      if (!mounted) return;
      final blocked = members.where(
        (member) =>
            _mealLocked(member.id) &&
            (_meals[member.id] ?? const [0, 0, 0]).any((v) => v > 0),
      );
      final inputs = [
        for (final member in members)
          if (!_mealLocked(member.id))
            MealInput(
              userId: member.id,
              breakfast: _meals[member.id]?[0] ?? 0,
              lunch: _meals[member.id]?[1] ?? 0,
              dinner: _meals[member.id]?[2] ?? 0,
            ),
      ];
      if (inputs.every((m) => m.total == 0)) {
        if (blocked.isNotEmpty) {
          setState(() => _mealDuplicateMessage = mealAlreadyMessage);
          showCompactSnackBar(context, message: mealAlreadyMessage);
        } else {
          showCompactSnackBar(
            context,
            message: 'অন্তত একজনের মিল বসিয়ে তারপর যোগ করুন',
          );
        }
        return;
      }
      setState(() => _mealDuplicateMessage = null);
      ok = await controller.addMeals(messId, inputs, date: _date);
      if (!ok && mounted) {
        // Someone saved in between: refresh the locks so the
        // already-added members show as locked, with the clear
        // duplicate message instead of a generic failure.
        await _loadAlreadyMeals();
        if (mounted &&
            (controller.errorMessage?.contains('ইতোমধ্যে') ?? false)) {
          setState(() => _mealDuplicateMessage = mealAlreadyMessage);
        }
      }
    } else {
      if (!(_formKey.currentState?.validate() ?? false)) {
        setState(() {
          _autovalidateMode = AutovalidateMode.onUserInteraction;
        });
        return;
      }
      if (_kind == EntryKind.deposit && _memberId == null) {
        showCompactSnackBar(context, message: 'মেম্বারের নাম সিলেক্ট করুন');
        return;
      }
      if (_kind == EntryKind.expense && _shareIds.isEmpty) {
        showCompactSnackBar(
          context,
          message: 'কমপক্ষে একজন সদস্য সিলেক্ট করুন',
        );
        return;
      }
      final value = double.parse(_amountController.text.trim());
      final expenseText = _expenseNoteController.text.trim();
      ok = switch (_kind) {
        EntryKind.bazar => await controller.addBazar(
          messId,
          value,
          _note,
          buyerId: _buyerId,
          depositAsBuyer: _depositAsBuyer,
          date: _date,
        ),
        EntryKind.deposit => await controller.addDeposit(
          messId,
          _memberId!,
          value,
          note: _note,
          date: _date,
        ),
        EntryKind.expense => await controller.addExpense(
          messId,
          value,
          expenseText.isEmpty ? 'অন্যান্য' : expenseText,
          shareUserIds: _shareIds.toList(),
          date: _date,
        ),
        EntryKind.meal => false,
      };
    }
    if (!mounted) return;
    if (ok) {
      await _showSuccess();
    } else if (controller.errorMessage != null) {
      showCompactSnackBar(context, message: controller.errorMessage!);
    }
  }

  // ---------- shared pieces ----------

  Widget _label(String text) => Padding(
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

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFFA8A29E), fontSize: 16),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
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
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: AppColors.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: AppColors.error, width: 1.6),
    ),
  );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    int maxLines = 1,
    String? Function(String?)? validator,
    ValueChanged<String>? onChanged,
  }) => TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    maxLines: maxLines,
    style: const TextStyle(fontSize: 16.5, color: AppColors.textBlack),
    decoration: _decoration(hint),
    validator: validator,
    onChanged: onChanged,
  );

  String? _amountValidator(String? value) {
    final parsed = double.tryParse((value ?? '').trim());
    if (parsed == null || parsed <= 0) return 'সঠিক পরিমাণ দিন';
    return null;
  }

  Widget _infoBanner(String text) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF3E4),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFFBE3C5)),
    ),
    child: Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFFFFE3D3),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.info_outline,
            color: AppColors.primaryDark,
            size: 24,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15.5,
              height: 1.35,
              color: Color(0xFF44403C),
            ),
          ),
        ),
      ],
    ),
  );

  String get _dateText => formatBanglaDate(_date);

  Widget _dateField(String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _label(label),
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              helpText: 'তারিখ সিলেক্ট করুন',
              cancelText: 'বাতিল',
              confirmText: 'ঠিক আছে',
              initialDate: _date,
              firstDate: DateTime(2024),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (picked != null) {
              setState(() {
                _date = picked;
                _mealDuplicateMessage = null;
              });
              _loadAlreadyMeals();
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  color: AppColors.primaryDark,
                  size: 26,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    _dateText,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textBlack,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_drop_down, color: Color(0xFF44403C)),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  Widget _avatar(MessMember member, {double radius = 22}) => UserAvatar(
    name: member.name,
    avatarUrl: member.avatarUrl,
    radius: radius,
  );

  Future<void> _pickMember(
    List<MessMember> members,
    String? selectedId,
    ValueChanged<String> onPick,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: instantSheetAnimationStyle(context),
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.75,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            children: [
              const Text(
                'মেম্বারের নাম সিলেক্ট করুন',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              for (final member in members)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ListTile(
                    leading: _avatar(member),
                    title: Text(
                      member.name.isEmpty ? 'সদস্য' : member.name,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: selectedId == member.id
                        ? const CircleAvatar(
                            radius: 15,
                            backgroundColor: AppColors.primary,
                            child: Icon(
                              Icons.check,
                              size: 17,
                              color: Colors.white,
                            ),
                          )
                        : null,
                    onTap: () => Navigator.pop(context, member.id),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onPick(picked);
  }

  Widget _memberDropdown(
    List<MessMember> members,
    String? selectedId,
    ValueChanged<String> onPick,
  ) {
    MessMember? selected;
    for (final m in members) {
      if (m.id == selectedId) selected = m;
    }
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: members.isEmpty
            ? null
            : () => _pickMember(members, selectedId, onPick),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              if (selected != null) ...[
                _avatar(selected, radius: 16),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  selected == null
                      ? 'মেম্বারের নাম সিলেক্ট করুন'
                      : (selected.name.isEmpty ? 'সদস্য' : selected.name),
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    color: selected == null
                        ? const Color(0xFF78716C)
                        : AppColors.textBlack,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_drop_down,
                color: AppColors.primaryDark,
                size: 28,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs() {
    Widget tab(EntryKind kind, String label) {
      final selected = _kind == kind;
      return Material(
        color: selected ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: kind == EntryKind.bazar
              ? () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.duty, arguments: widget.mess)
              : () => setState(() => _kind = kind),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : const Color(0xFF44403C),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(child: tab(EntryKind.bazar, 'বাজার')),
        const SizedBox(width: 14),
        Expanded(child: tab(EntryKind.expense, 'অন্যান্য খরচ')),
      ],
    );
  }

  Widget _submitButton(String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        width: double.infinity,
        height: 62,
        child: FilledButton(
          onPressed: widget.accountsController.isSaving
              ? null
              : () {
                  final reason = _disabledReason;
                  if (reason != null) {
                    showCompactSnackBar(context, message: reason);
                  } else {
                    _submit();
                  }
                },
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            // Solid orange even while disabled (amount/member
            // still missing): never the washed-out pale wash.
            disabledBackgroundColor: AppColors.primary,
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: widget.accountsController.isSaving
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: Colors.white,
                  ),
                )
              : Text(label),
        ),
      ),
      if (_disabledReason != null && !widget.accountsController.isSaving)
        DisabledReason(reason: _disabledReason!),
    ],
  );

  // ---------- meal ----------

  Widget _stepper(String userId, int part, {bool locked = false}) {
    final values = _meals.putIfAbsent(userId, () => [0, 0, 0]);
    final value = values[part];
    void change(double delta) {
      final next = (value + delta).clamp(0.0, 3.0);
      setState(() => values[part] = next);
    }

    return Column(
      children: [
        Text(
          _mealLabels[part],
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.textBlack,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _roundButton(
                Icons.remove,
                !locked && value > 0 ? () => change(-0.5) : null,
              ),
              Container(
                width: 38,
                padding: const EdgeInsets.symmetric(vertical: 7),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  formatAmount(value),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _roundButton(
                Icons.add,
                !locked && value < 3 ? () => change(0.5) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roundButton(IconData icon, VoidCallback? onTap) {
    final enabled = onTap != null;
    return Material(
      color: enabled && icon == Icons.add
          ? AppColors.primary
          : const Color(0xFFF5F5F4),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            size: 20,
            color: enabled && icon == Icons.add
                ? Colors.white
                : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  /// মিল যুক্ত | মিল রিকুয়েস্ট pill tabs (Mess Manager layout).
  Widget _mealTabs() {
    Widget tab(String label, bool selected, VoidCallback onTap) {
      return Material(
        color: selected ? AppColors.primary : Colors.white,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : const Color(0xFF44403C),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(child: tab('মিল যুক্ত', true, () {})),
        const SizedBox(width: 14),
        Expanded(
          child: tab(
            'মিল রিকুয়েস্ট',
            false,
            () =>
                Navigator.of(context)
                    .pushNamed(AppRoutes.mealRequest, arguments: widget.mess),
          ),
        ),
      ],
    );
  }

  Widget _mealForm(List<MessMember> members) {
    final visible = _mealScopeId == null
        ? members
        : members.where((m) => m.id == _mealScopeId).toList();
    final allAlready =
        members.isNotEmpty && members.every((m) => _mealLocked(m.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _mealTabs(),
        const SizedBox(height: 22),
        _label('মেম্বার সংখ্যা সিলেক্ট করুন'),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () async {
              final picked = await showModalBottomSheet<String>(
                context: context,
                sheetAnimationStyle: instantSheetAnimationStyle(context),
                backgroundColor: AppColors.background,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                builder: (sheetContext) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.groups_outlined,
                          color: AppColors.primaryDark,
                        ),
                        title: const Text('সকল মেম্বারের মিল যুক্ত'),
                        onTap: () => Navigator.pop(sheetContext, ''),
                      ),
                      for (final member in members)
                        ListTile(
                          leading: _avatar(member, radius: 18),
                          title: Text(
                            member.name.isEmpty ? 'সদস্য' : member.name,
                          ),
                          onTap: () => Navigator.pop(sheetContext, member.id),
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
              if (picked != null) {
                setState(() => _mealScopeId = picked.isEmpty ? null : picked);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _mealScopeId == null
                          ? 'সকল মেম্বারের মিল যুক্ত'
                          : '${members.where((m) => m.id == _mealScopeId).firstOrNull?.name ?? 'সদস্য'}-এর মিল যুক্ত',
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textBlack,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    color: AppColors.primaryDark,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        _dateField('মিলের তারিখ সিলেক্ট করুন'),
        if (allAlready) ...[
          const SizedBox(height: 14),
          const Text(
            'এই তারিখের মিল ইতোমধ্যে তোলা হয়েছে, '
            'মাসের বিস্তারিত হিসাব থেকে এডিট করুন।',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: AppColors.error,
            ),
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(
              child: Text(
                'মেম্বারদের মিল সংখ্যা সেট করুন',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textBlack,
                ),
              ),
            ),
            const Icon(
              Icons.edit_outlined,
              size: 20,
              color: AppColors.primaryDark,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (widget.messController.isLoadingMembers &&
            widget.messController.members.isEmpty)
          const AppLoadingIndicator()
        else
          for (final member in visible)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      _avatar(member),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          member.name.isEmpty ? 'সদস্য' : member.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'মোট: ${formatAmount((_meals[member.id] ?? [0, 0, 0]).fold(0.0, (a, b) => a + b))}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  if (_mealLocked(member.id)) ...[
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'এই তারিখের মিল তোলা হয়ে গেছে',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _stepper(
                          member.id,
                          0,
                          locked: _mealLocked(member.id),
                        ),
                      ),
                      Expanded(
                        child: _stepper(
                          member.id,
                          1,
                          locked: _mealLocked(member.id),
                        ),
                      ),
                      Expanded(
                        child: _stepper(
                          member.id,
                          2,
                          locked: _mealLocked(member.id),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }

  // ---------- forms ----------

  List<Widget> _bazarForm(List<MessMember> members) => [
    _infoBanner('দৈনিক বাজারের খরচ যুক্ত করুন, যার সাথে মিল রেট সম্পর্কিত।'),
    const SizedBox(height: 22),
    _dateField('খরচের তারিখ'),
    const SizedBox(height: 20),
    _label('বাজার খরচের পরিমাণ'),
    _field(
      controller: _amountController,
      hint: 'যেমন: 1000',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: _amountValidator,
      onChanged: _onAmountChanged,
    ),
    const SizedBox(height: 20),
    _label('বাজার তালিকা (বাধ্যতামূলক নয়)'),
    _field(controller: _noteController, hint: 'চাল, তেল, মাছ...', maxLines: 4),
    const SizedBox(height: 20),
    _label('বাজারকারীর নাম সিলেক্ট করুন'),
    if (widget.messController.isLoadingMembers &&
        widget.messController.members.isEmpty)
      const AppLoadingIndicator()
    else
      _memberDropdown(members, _buyerId, (id) => setState(() => _buyerId = id)),
    const SizedBox(height: 16),
    InkWell(
      onTap: () => setState(() => _depositAsBuyer = !_depositAsBuyer),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _depositAsBuyer ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: _depositAsBuyer
                      ? AppColors.primary
                      : AppColors.primaryDark,
                  width: 2,
                ),
              ),
              child: _depositAsBuyer
                  ? const Icon(Icons.check, size: 17, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'সমপরিমাণ টাকা বাজারকারীর নামে জমা করুন?',
                style: TextStyle(fontSize: 15.5, color: AppColors.textBlack),
              ),
            ),
          ],
        ),
      ),
    ),
  ];

  List<Widget> _expenseForm(List<MessMember> members, double amount) {
    final perPerson = _shareIds.isEmpty ? 0.0 : amount / _shareIds.length;
    return [
      _infoBanner('অন্যান্য খরচের সাথে মিল হিসাবের কোন সম্পর্ক নেই'),
      const SizedBox(height: 22),
      _dateField('খরচের তারিখ'),
      const SizedBox(height: 20),
      _label('খরচ তালিকা'),
      _field(
        controller: _expenseNoteController,
        hint: 'যেমন: নেট বিল, গ্যাস বিল',
        maxLines: 3,
      ),
      const SizedBox(height: 20),
      _label('সর্বমোট খরচের পরিমাণ'),
      _field(
        controller: _amountController,
        hint: 'যেমন: 500',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: _amountValidator,
        onChanged: _onAmountChanged,
      ),
      const SizedBox(height: 22),
      Text(
        _shareIds.isEmpty
            ? 'কমপক্ষে একজন সদস্য সিলেক্ট করুন'
            : 'সিলেক্ট করা মেম্বারদের নামে ${formatAmount(perPerson)} ৳ অন্যান্য খরচ উঠবে',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          height: 1.4,
          color: _shareIds.isEmpty ? AppColors.error : AppColors.primaryDark,
        ),
      ),
      const SizedBox(height: 18),
      if (widget.messController.isLoadingMembers &&
          widget.messController.members.isEmpty)
        const AppLoadingIndicator()
      else
        for (final member in members)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                leading: _avatar(member, radius: 26),
                title: Text(
                  member.name.isEmpty ? 'সদস্য' : member.name,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: _shareIds.contains(member.id)
                    ? const CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.primary,
                        child: Icon(Icons.check, size: 18, color: Colors.white),
                      )
                    : const Icon(
                        Icons.circle_outlined,
                        size: 32,
                        color: Color(0xFFA8A29E),
                      ),
                onTap: () => setState(() {
                  _sharesTouched = true;
                  if (_shareIds.contains(member.id)) {
                    _shareIds.remove(member.id);
                  } else {
                    _shareIds.add(member.id);
                  }
                }),
              ),
            ),
          ),
    ];
  }

  List<Widget> _depositForm(List<MessMember> members) => [
    _infoBanner('যখন মেম্বার মেসে টাকা জমা দেবে, এই অপশন থেকে যুক্ত করুন'),
    const SizedBox(height: 22),
    _dateField('টাকা জমাদানের তারিখ'),
    const SizedBox(height: 20),
    _label('টাকার পরিমাণ'),
    _field(
      controller: _amountController,
      hint: 'যেমন: 3000',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: _amountValidator,
      onChanged: _onAmountChanged,
    ),
    const SizedBox(height: 20),
    _label('টাকা জমা দানকারী মেম্বার'),
    if (widget.messController.isLoadingMembers &&
        widget.messController.members.isEmpty)
      const AppLoadingIndicator()
    else
      _memberDropdown(
        members,
        _memberId,
        (id) => setState(() => _memberId = id),
      ),
    const SizedBox(height: 20),
    _label('টাকা জমা সংক্রান্ত নোট (বাধ্যতামূলক নয়)'),
    _field(
      controller: _noteController,
      hint: 'যেমন: বাসা ভাড়া, মিলের টাকা',
      maxLines: 4,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isExpenseScreen =
        widget.kind == EntryKind.bazar || widget.kind == EntryKind.expense;
    return UnsavedChangesGuard(
      isDirty: () => _isDirty,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              widget.accountsController,
              widget.messController,
            ]),
            builder: (context, _) {
              final members = widget.messController.members;
              if (_buyerId == null && members.isNotEmpty) {
                _buyerId = members.first.id;
              }
              if (!_sharesTouched && members.isNotEmpty) {
                _shareIds
                  ..clear()
                  ..addAll(members.map((m) => m.id));
              }
              final amount =
                  double.tryParse(_amountController.text.trim()) ?? 0;
              return Form(
                autovalidateMode: _autovalidateMode,
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                  children: [
                    Row(
                      children: [
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => Navigator.of(context).maybePop(),
                            child: const SizedBox(
                              width: 52,
                              height: 52,
                              child: Icon(
                                Icons.arrow_back,
                                color: AppColors.textBlack,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          _kind.title,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textBlack,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    if (isExpenseScreen) ...[
                      _tabs(),
                      const SizedBox(height: 20),
                    ],
                    if (_kind == EntryKind.meal &&
                        widget.accountsController.hasLoadedSummary &&
                        widget.accountsController.summary.totalBazar <= 0 &&
                        _date.year ==
                            widget.accountsController.selectedMonth.year &&
                        _date.month ==
                            widget.accountsController.selectedMonth.month) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.errorSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.shopping_cart_outlined,
                              color: AppColors.error,
                              size: 20,
                            ),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                AccountsController.bazarFirstMessage,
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
                      const SizedBox(height: 16),
                    ],
                    if (_kind == EntryKind.meal) _mealForm(members),
                    if (_kind == EntryKind.bazar) ..._bazarForm(members),
                    if (_kind == EntryKind.expense)
                      ..._expenseForm(members, amount),
                    if (_kind == EntryKind.deposit) ..._depositForm(members),
                    if (_mealDuplicateMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _mealDuplicateMessage!,
                        style: const TextStyle(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                    ] else if (widget.accountsController.errorMessage !=
                        null) ...[
                      const SizedBox(height: 16),
                      Text(
                        widget.accountsController.errorMessage!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ],
                    const SizedBox(height: 26),
                    _submitButton(switch (_kind) {
                      EntryKind.meal =>
                        _isMealEdit ? 'মিল সেভ করুন' : 'মিল যুক্ত করুন',
                      EntryKind.deposit => 'টাকা জমা করুন',
                      _ => 'খরচ যুক্ত করুন',
                    }),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
