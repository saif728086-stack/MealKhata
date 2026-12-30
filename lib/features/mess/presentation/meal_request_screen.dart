import 'package:material_ui/material_ui.dart';

import '../../../core/live_refresh.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/mess.dart';
import 'mess_controller.dart';

/// মিল রিকুয়েস্ট: a member asks for meal on/off on a date;
/// the manager approves or rejects from the manager panel.
/// Free for everyone (premium feature elsewhere).
class MealRequestScreen extends StatefulWidget {
  const MealRequestScreen({
    super.key,
    required this.mess,
    required this.controller,
  });

  final Mess mess;
  final MessController controller;

  @override
  State<MealRequestScreen> createState() => _MealRequestScreenState();
}

class _MealRequestScreenState extends State<MealRequestScreen> {
  DateTime _date = DateTime.now();
  bool _mealOn = true;
  double _quantity = 1;
  bool _sending = false;
  final _noteController = TextEditingController();
  List<MealRequest> _mine = const [];
  final _live = LiveRefresher();

  @override
  void initState() {
    super.initState();
    _loadMine();
    // Manager decision shows here without re-entering.
    _live.start(() async {
      if (!_sending) await _loadMine();
    });
  }

  @override
  void dispose() {
    _live.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadMine() async {
    final rows = await widget.controller.myMealRequests(widget.mess.id);
    if (mounted) setState(() => _mine = rows);
  }

  String _fmtDate(DateTime date) => formatBanglaDate(date);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'তারিখ সিলেক্ট করুন',
      cancelText: 'বাতিল',
      confirmText: 'ঠিক আছে',
      initialDate: _date,
      firstDate: DateTime(now.year, now.month - 1, 1),
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    final ok = await widget.controller.createMealRequest(
      messId: widget.mess.id,
      date: _date,
      mealOn: _mealOn,
      quantity: _quantity,
      note: _noteController.text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'রিকুয়েস্ট পাঠানো হয়েছে। ম্যানেজার অনুমোদন করলেই হিসাব হবে।'
              : (widget.controller.errorMessage ?? 'রিকুয়েস্ট পাঠানো যায়নি।'),
        ),
      ),
    );
    if (ok) {
      _noteController.clear();
      await _loadMine();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('মিল রিকুয়েস্ট')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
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
                    'কোনো দিন মিল চালু বা বন্ধ করতে চাইলে এখানে '
                    'রিকুয়েস্ট পাঠান। ম্যানেজার অনুমোদন করলেই হবে।',
                    style: TextStyle(fontSize: 13.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'তারিখ',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_outlined,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _fmtDate(_date),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_drop_down,
                      color: AppColors.textBlack,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'মিল চালু নাকি বন্ধ?',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _choice(true, 'মিল চালু', Icons.restaurant)),
              const SizedBox(width: 12),
              Expanded(
                child: _choice(false, 'মিল বন্ধ', Icons.no_meals_outlined),
              ),
            ],
          ),
          if (_mealOn) ...[
            const SizedBox(height: 22),
            const Text(
              'কয় মিল?',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    color: AppColors.primaryDark,
                    onPressed: _quantity > 0.5
                        ? () => setState(() => _quantity -= 0.5)
                        : null,
                  ),
                  Text(
                    '${formatAmount(_quantity)} মিল',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    color: AppColors.primaryDark,
                    onPressed: _quantity < 10
                        ? () => setState(() => _quantity += 0.5)
                        : null,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Text(
            'নোট লিখুন (ঐচ্ছিক)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteController,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'যেমন: বাড়ি যাবো, মিল বন্ধ থাকবে',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
          const SizedBox(height: 26),
          AppPrimaryButton(
            label: _sending ? 'পাঠানো হচ্ছে...' : 'রিকুয়েস্ট পাঠান',
            icon: Icons.send_outlined,
            onPressed: _sending ? null : _send,
          ),
          if (_mine.isNotEmpty) ...[
            const SizedBox(height: 30),
            const Text(
              'আমার রিকুয়েস্ট',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            for (final request in _mine) _requestCard(request),
          ],
        ],
      ),
    );
  }

  Widget _choice(bool on, String label, IconData icon) {
    final selected = _mealOn == on;
    return Material(
      color: selected ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _mealOn = on),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 26,
                color: selected ? Colors.white : AppColors.primaryDark,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _requestCard(MealRequest request) {
    // Status icon matches the decision: green tick only when
    // approved, red cross when rejected.
    final (label, color, statusIcon) = switch (request.status) {
      'approved' => ('অনুমোদিত', AppColors.success, Icons.check_circle),
      'rejected' => ('বাতিল', AppColors.error, Icons.cancel),
      _ => ('অপেক্ষায়', AppColors.primaryDark, Icons.hourglass_top_rounded),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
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
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              request.mealOn ? Icons.restaurant : Icons.no_meals_outlined,
              color: AppColors.primaryDark,
              size: 21,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.mealOn
                      ? 'মিল চালু (${formatAmount(request.quantity)} মিল)'
                      : 'মিল বন্ধ',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _fmtDate(request.date),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textBlack,
                  ),
                ),
                if (request.note != null && request.note!.isNotEmpty)
                  Text(
                    'নোট: ${request.note}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textBlack,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, size: 14, color: color),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
