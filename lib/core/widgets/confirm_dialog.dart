import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../motion.dart';
import 'neon_toggle.dart';

/// Beautiful shared confirmation popup (Rayhan): cream rounded
/// card, soft icon circle, title, detail in a soft peach inner
/// box, warning text, and two equal side-by-side buttons.
///
/// The theme gives FilledButton an infinite minimum width, so a
/// plain AlertDialog actions list stacks the buttons and leaves
/// the cancel text stuck in a corner. This dialog always lays
/// the two buttons out in an equal Row.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? detail,
  String? warning,
  String cancelLabel = 'বাতিল',
  required String confirmLabel,
  Color confirmColor = AppColors.primary,
  Color? iconColor,
  Color? iconBackground,

  /// Neon lock/bell toggles: the icon circle and the confirm
  /// button glow in the confirm colour on the cream card.
  bool neonGlow = false,
}) async {
  var tapped = false;
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: iconBackground ?? AppColors.primarySoft,
                  shape: BoxShape.circle,
                  border: neonGlow
                      ? Border.all(
                          color: (iconColor ?? confirmColor).withValues(
                            alpha: 0.65,
                          ),
                          width: 1.4,
                        )
                      : null,
                  boxShadow: neonGlow
                      ? neonGlowShadows(iconColor ?? confirmColor)
                      : const [],
                ),
                child: Icon(icon, color: iconColor ?? confirmColor, size: 30),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textBlack,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textBlack,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              if (warning != null) ...[
                const SizedBox(height: 14),
                Text(
                  warning,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textBlack,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              StatefulBuilder(
                builder: (context, setState) {
                  void choose(bool value) {
                    if (tapped) return;
                    tapped = true;
                    setState(() {});
                    Navigator.of(dialogContext).pop(value);
                  }

                  return Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            onPressed: tapped ? null : () => choose(false),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textBlack,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.border),
                              minimumSize: const Size(0, 52),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                cancelLabel,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: neonGlow
                                ? neonGlowShadows(confirmColor, strength: 0.8)
                                : const [],
                          ),
                          child: FilledButton(
                            onPressed: tapped ? null : () => choose(true),
                            style: FilledButton.styleFrom(
                              backgroundColor: confirmColor,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 52),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                confirmLabel,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return yes ?? false;
}
