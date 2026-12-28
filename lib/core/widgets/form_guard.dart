import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import 'confirm_dialog.dart';

/// Banner shown when cached (last-seen) data is on screen because
/// the network load failed.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryLight),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off_outlined, color: AppColors.primaryDark),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'অফলাইন — শেষ দেখা হিসাব দেখানো হচ্ছে',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textBlack,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small helper text under a disabled submit button explaining
/// why it cannot be pressed yet.
class DisabledReason extends StatelessWidget {
  const DisabledReason({super.key, required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.textBlack),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              reason,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textBlack,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Confirm leaving a form with unsaved changes.
/// Returns true when the user agrees to leave.
Future<bool> confirmDiscardChanges(BuildContext context) {
  return showConfirmDialog(
    context,
    icon: Icons.edit_note_outlined,
    title: 'পরিবর্তন সংরক্ষণ হয়নি, বের হবেন?',
    warning: 'যা লিখেছেন তা সেভ করা হয়নি। বের হলে লেখাগুলো হারিয়ে যাবে।',
    cancelLabel: 'থাকুন',
    confirmLabel: 'বের হন',
  );
}

/// Wraps a form screen: back navigation with unsaved changes
/// asks first. [isDirty] is read at pop time.
class UnsavedChangesGuard extends StatelessWidget {
  const UnsavedChangesGuard({
    super.key,
    required this.isDirty,
    required this.child,
  });

  final bool Function() isDirty;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (!isDirty()) {
          Navigator.of(context).pop();
          return;
        }
        final leave = await confirmDiscardChanges(context);
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: child,
    );
  }
}
