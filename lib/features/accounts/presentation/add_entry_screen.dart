import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';
import 'accounts_controller.dart';

enum EntryKind { meal, bazar, deposit, expense }

extension EntryKindLabel on EntryKind {
  String get title => switch (this) {
    EntryKind.meal => 'মিল যোগ করুন',
    EntryKind.bazar => 'বাজার খরচ যোগ করুন',
    EntryKind.deposit => 'জমা যোগ করুন',
    EntryKind.expense => 'অন্যান্য খরচ যোগ করুন',
  };
  bool get needsMember => this == EntryKind.meal || this == EntryKind.deposit;
}

/// One form for meal / bazar / deposit / shared expense entry.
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
  String _category = 'বিদ্যুৎ';

  static const _categories = [
    'বিদ্যুৎ',
    'গ্যাস',
    'ওয়াইফাই',
    'পানি',
    'অন্যান্য',
  ];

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

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final value = double.parse(_amountController.text.trim());
    final controller = widget.accountsController;
    final messId = widget.mess.id;
    final ok = switch (widget.kind) {
      EntryKind.meal => await controller.addMeal(messId, _memberId!, value),
      EntryKind.bazar => await controller.addBazar(
        messId,
        value,
        _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      ),
      EntryKind.deposit => await controller.addDeposit(
        messId,
        _memberId!,
        value,
      ),
      EntryKind.expense => await controller.addExpense(
        messId,
        value,
        _category,
      ),
    };
    if (ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('হিসাব যোগ হয়েছে')));
      Navigator.of(context).pop();
    }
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
          if (widget.kind.needsMember &&
              _memberId == null &&
              members.isNotEmpty) {
            _memberId = members.first.id;
          }
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              children: [
                if (widget.kind.needsMember) ...[
                  const Text(
                    'সদস্য',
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
                            selected: _memberId == member.id,
                            selectedColor: AppColors.primarySoft,
                            onSelected: (_) =>
                                setState(() => _memberId = member.id),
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
                AppTextField(
                  controller: _amountController,
                  label: widget.kind == EntryKind.meal
                      ? 'মিলের পরিমাণ'
                      : 'টাকার পরিমাণ',
                  hint: widget.kind == EntryKind.meal ? 'যেমন: ২' : 'যেমন: ৫০০',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    final parsed = double.tryParse((value ?? '').trim());
                    if (parsed == null || parsed <= 0) {
                      return 'সঠিক পরিমাণ দিন';
                    }
                    return null;
                  },
                ),
                if (widget.kind == EntryKind.bazar) ...[
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _noteController,
                    label: 'বিবরণ (ঐচ্ছিক)',
                    hint: 'যেমন: চাল, ডিম, সবজি',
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
