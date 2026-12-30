import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../features/accounts/domain/accounts.dart';
import '../utils/amount_format.dart';

/// বাজার হয়েছে confirm dialog. When the duty carries money,
/// an optional বেঁচে যাওয়া টাকা field is shown: leftover stays
/// in the mess (only amount - leftover becomes bazar expense
/// on manager approve). Returns null on cancel, otherwise the
/// leftover (0 = none / no amount).
Future<double?> showBazarConfirmDialog(
  BuildContext context, {
  required double? bazarAmount,
  String title = 'বাজার হয়েছে?',
  String message = 'ম্যানেজারের কাছে অনুমোদনের জন্য যাবে।',
  String confirmLabel = 'হ্যাঁ, হয়েছে',
}) async {
  final controller = TextEditingController();
  String? error;
  final result = await showDialog<double>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (bazarAmount != null && bazarAmount > 0) ...[
              const SizedBox(height: 14),
              Text(
                'টাকা নিয়ে গিয়েছিলেন: ${formatAmount(bazarAmount)} টাকা',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'বেঁচে যাওয়া টাকা (ঐচ্ছিক)',
                  hintText: '0',
                  errorText: error,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'বেঁচে যাওয়া টাকা মেসেই থাকবে, বাজার খরচে যোগ হবে না।',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () {
              if (bazarAmount == null || bazarAmount <= 0) {
                Navigator.of(dialogContext).pop(0.0);
                return;
              }
              final raw = controller.text.trim();
              if (raw.isEmpty) {
                Navigator.of(dialogContext).pop(0.0);
                return;
              }
              final (value, ok) = BazarDuty.parseAmountInput(raw);
              if (!ok || value == null || value > bazarAmount) {
                setState(
                  () => error =
                      'বেঁচে যাওয়া টাকা নিয়ে যাওয়া টাকার বেশি হতে পারবে না',
                );
                return;
              }
              Navigator.of(dialogContext).pop(value);
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
}
