import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';

enum EntryKind { meal, bazar, deposit, expense }

extension EntryKindLabel on EntryKind {
  String get title => switch (this) {
    EntryKind.meal => 'মিল যোগ করুন',
    EntryKind.bazar => 'বাজার খরচ যোগ করুন',
    EntryKind.deposit => 'জমা যোগ করুন',
    EntryKind.expense => 'অন্যান্য খরচ যোগ করুন',
  };
  bool get needsMember => this == EntryKind.deposit;
}

String _fmt(double value) {
  final text = value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(1);
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return text.split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : digits[i];
  }).join();
}

/// Entry form: meal (all members, সকাল/দুপুর/রাত steppers), bazar
/// (buyer select + optional deposit in buyer's name), deposit (note),
/// shared expense (member multi-select with per-person share).
class AddEntryScreen extends StatefulWidget {
  const AddEntryScreen({
    super.key,
    required this.kind,
    required this.mess,
    required this.accountsController,
    required this.messController,
  });

  final EntryKind kind;
  final Mess mess;
  final AccountsController accountsController;
  final MessController messController;

  @override
  State<AddEntryScreen> createState() => _AddEntryScreenState();
}

class _AddEntryScreenState extends State<AddEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  String? _memberId;
  String? _buyerId;
  bool _depositAsBuyer = false;
  String _category = 'বিদ্যুৎ';
  final Set<String> _shareIds = {};
  bool _sharesTouched = false;

  /// userId -> [breakfast, lunch, dinner]
  final Map<String, List<double>> _meals = {};

  static const _categories = [
    'বিদ্যুৎ',
    'গ্যাস',
    'ওয়াইফাই',
    'পানি',
    'অন্যান্য',
  ];
  static const _mealLabels = ['সকাল', 'দুপুর', 'রাত'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.messController.loadMembers(widget.mess.id);
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String? get _note =>
      _noteController.text.trim().isEmpty ? null : _noteController.text.trim();

  void _reset() {
    _amountController.clear();
    _noteController.clear();
    _meals.clear();
    _depositAsBuyer = false;
    setState(() {});
  }

  Future<void> _showSuccess() async {
    final again = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle,
                color: AppColors.success,
                size: 52,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'হিসাব যোগ হয়েছে',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text(
              'সবার dashboard-এ নতুন হিসাব দেখা যাবে।',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('আরো যোগ করুন'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('ড্যাশবোর্ডে যান'),
              ),
            ),
          ],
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
    if (widget.kind == EntryKind.meal) {
      final inputs = [
        for (final member in members)
          MealInput(
            userId: member.id,
            breakfast: _meals[member.id]?[0] ?? 0,
            lunch: _meals[member.id]?[1] ?? 0,
            dinner: _meals[member.id]?[2] ?? 0,
          ),
      ];
      if (inputs.every((m) => m.total == 0)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('অন্তত একজনের মিল বসান')));
        return;
      }
      ok = await controller.addMeals(messId, inputs);
    } else {
      if (!(_formKey.currentState?.validate() ?? false)) return;
      final value = double.parse(_amountController.text.trim());
      ok = switch (widget.kind) {
        EntryKind.bazar => await controller.addBazar(
          messId,
          value,
          _note,
          buyerId: _buyerId,
          depositAsBuyer: _depositAsBuyer,
        ),
        EntryKind.deposit => await controller.addDeposit(
          messId,
          _memberId!,
          value,
          note: _note,
        ),
        EntryKind.expense => await controller.addExpense(
          messId,
          value,
          _category,
          shareUserIds: _shareIds.toList(),
        ),
        EntryKind.meal => false,
      };
    }
    if (ok && mounted) await _showSuccess();
  }

  Widget _memberChips(List<MessMember> members) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final member in members)
          ChoiceChip(
            avatar: CircleAvatar(
              backgroundColor: AppColors.primarySoft,
              child: Text(
                (member.name.isEmpty ? 'স' : member.name[0]).toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            label: Text(member.name.isEmpty ? 'সদস্য' : member.name),
            selected: _memberId == member.id,
            selectedColor: AppColors.primarySoft,
            onSelected: (_) => setState(() => _memberId = member.id),
          ),
      ],
    );
  }

  Widget _stepper(String userId, int part) {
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
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _roundButton(Icons.remove, value > 0 ? () => change(-0.5) : null),
            Container(
              width: 38,
              padding: const EdgeInsets.symmetric(vertical: 7),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _fmt(value),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _roundButton(Icons.add, value < 3 ? () => change(0.5) : null),
          ],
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
          width: 30,
          height: 30,
          child: Icon(
            icon,
            size: 16,
            color: enabled && icon == Icons.add
                ? Colors.white
                : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _mealForm(List<MessMember> members) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.messController.isLoadingMembers)
          const AppLoadingIndicator()
        else
          for (final member in members)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          (member.name.isEmpty ? 'স' : member.name[0])
                              .toUpperCase(),
                          style: const TextStyle(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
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
                        'মোট: ${_fmt((_meals[member.id] ?? [0, 0, 0]).fold(0.0, (a, b) => a + b))}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _stepper(member.id, 0)),
                      Expanded(child: _stepper(member.id, 1)),
                      Expanded(child: _stepper(member.id, 2)),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.kind.title)),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          widget.accountsController,
          widget.messController,
        ]),
        builder: (context, _) {
          final members = widget.messController.members;
          if (_memberId == null && members.isNotEmpty) {
            _memberId = members.first.id;
          }
          if (_buyerId == null && members.isNotEmpty) {
            _buyerId = members.first.id;
          }
          if (widget.kind == EntryKind.expense &&
              !_sharesTouched &&
              members.isNotEmpty) {
            _shareIds
              ..clear()
              ..addAll(members.map((m) => m.id));
          }
          final amount = double.tryParse(_amountController.text.trim()) ?? 0;
          final perPerson = _shareIds.isEmpty ? 0.0 : amount / _shareIds.length;
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              children: [
                if (widget.kind == EntryKind.meal) _mealForm(members),
                if (widget.kind == EntryKind.deposit) ...[
                  const Text(
                    'সদস্য',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (widget.messController.isLoadingMembers)
                    const AppLoadingIndicator()
                  else
                    _memberChips(members),
                  const SizedBox(height: 22),
                ],
                if (widget.kind == EntryKind.bazar) ...[
                  const Text(
                    'বাজারকারী',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (widget.messController.isLoadingMembers)
                    const AppLoadingIndicator()
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final member in members)
                          ChoiceChip(
                            label: Text(
                              member.name.isEmpty ? 'সদস্য' : member.name,
                            ),
                            selected: _buyerId == member.id,
                            selectedColor: AppColors.primarySoft,
                            onSelected: (_) =>
                                setState(() => _buyerId = member.id),
                          ),
                      ],
                    ),
                  const SizedBox(height: 22),
                ],
                if (widget.kind == EntryKind.expense) ...[
                  const Text(
                    'খরচের ধরন',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final category in _categories)
                        ChoiceChip(
                          label: Text(category),
                          selected: _category == category,
                          selectedColor: AppColors.primarySoft,
                          onSelected: (_) =>
                              setState(() => _category = category),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                ],
                if (widget.kind != EntryKind.meal)
                  AppTextField(
                    controller: _amountController,
                    label: 'পরিমাণ',
                    hint: '1000',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      final parsed = double.tryParse((value ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'সঠিক পরিমাণ দিন';
                      }
                      return null;
                    },
                  ),
                if (widget.kind == EntryKind.bazar ||
                    widget.kind == EntryKind.deposit) ...[
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _noteController,
                    label: widget.kind == EntryKind.bazar
                        ? 'বাজার তালিকা (ঐচ্ছিক)'
                        : 'নোট',
                    hint: widget.kind == EntryKind.bazar
                        ? 'চাল, তেল, মাছ...'
                        : 'নোট লিখুন',
                  ),
                ],
                if (widget.kind == EntryKind.bazar)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('বাজারকারীর নামে জমা করুন'),
                    value: _depositAsBuyer,
                    onChanged: (v) =>
                        setState(() => _depositAsBuyer = v ?? false),
                  ),
                if (widget.kind == EntryKind.expense) ...[
                  const SizedBox(height: 22),
                  const Text(
                    'সদস্য',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  if (widget.messController.isLoadingMembers)
                    const AppLoadingIndicator()
                  else
                    for (final member in members)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primarySoft,
                            child: Text(
                              (member.name.isEmpty ? 'স' : member.name[0])
                                  .toUpperCase(),
                              style: const TextStyle(
                                color: AppColors.primaryDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          title: Text(
                            member.name.isEmpty ? 'সদস্য' : member.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: _shareIds.contains(member.id)
                              ? const CircleAvatar(
                                  radius: 15,
                                  backgroundColor: AppColors.primary,
                                  child: Icon(
                                    Icons.check,
                                    size: 17,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.circle_outlined,
                                  color: AppColors.textSecondary,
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
                  if (_shareIds.isNotEmpty && amount > 0)
                    Text(
                      'প্রতিজন ${_fmt(perPerson)}৳',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryDark,
                      ),
                    ),
                ],
                if (widget.accountsController.errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    widget.accountsController.errorMessage!,
                    style: const TextStyle(color: AppColors.error),
                  ),
                ],
                const SizedBox(height: 28),
                AppPrimaryButton(
                  label: 'যোগ করুন',
                  isLoading: widget.accountsController.isSaving,
                  onPressed: _submit,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
