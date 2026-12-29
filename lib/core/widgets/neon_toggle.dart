import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../motion.dart';

/// Neon glow shadows for a toggle in its lit state: a tight bright
/// halo plus a wider soft one, so the control looks lit from
/// inside on the cream background.
List<BoxShadow> neonGlowShadows(Color color, {double strength = 1}) => [
  BoxShadow(
    color: color.withValues(alpha: 0.55 * strength),
    blurRadius: 10 * strength,
    spreadRadius: 1,
  ),
  BoxShadow(
    color: color.withValues(alpha: 0.35 * strength),
    blurRadius: 22 * strength,
    spreadRadius: 2,
  ),
];

/// Neon pill switch (Rayhan, 2026-12-29): glowing track with a
/// white thumb carrying the state icon — lock/check for the member
/// permission, bell for chat notifications. Cream/orange family:
/// orange glow when off/locked, [onColor] glow when on.
class NeonToggleSwitch extends StatelessWidget {
  const NeonToggleSwitch({
    super.key,
    required this.value,
    required this.onIcon,
    required this.offIcon,
    this.onColor = AppColors.success,
    this.offColor = AppColors.primary,
    this.busy = false,
  });

  final bool value;
  final IconData onIcon;
  final IconData offIcon;
  final Color onColor;
  final Color offColor;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final lit = value ? onColor : offColor;
    final duration = durationOrZero(context, const Duration(milliseconds: 280));
    return AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      width: 54,
      height: 30,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: value
              ? [onColor, const Color(0xFF22C55E)]
              : [AppColors.primaryLight, offColor],
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: lit.withValues(alpha: 0.65), width: 1.2),
        boxShadow: neonGlowShadows(lit, strength: value ? 1 : 0.75),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: Curves.easeOut,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: lit.withValues(alpha: 0.45),
                blurRadius: 6,
                spreadRadius: 0.5,
              ),
            ],
          ),
          child: busy
              ? Padding(
                  padding: const EdgeInsets.all(5),
                  child: CircularProgressIndicator(strokeWidth: 2, color: lit),
                )
              : Icon(value ? onIcon : offIcon, size: 14, color: lit),
        ),
      ),
    );
  }
}

/// Neon circular icon button for the chat header bell: lit orange
/// glow while chat notifications are on, dim cream with no glow
/// while muted, so the state reads at a glance.
class NeonIconButton extends StatelessWidget {
  const NeonIconButton({
    super.key,
    required this.icon,
    required this.active,
    required this.onPressed,
    this.tooltip,
    this.glowColor = AppColors.primary,
  });

  final IconData icon;
  final bool active;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    final duration = durationOrZero(context, const Duration(milliseconds: 280));
    final button = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOut,
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active
                  ? const LinearGradient(
                      colors: [AppColors.primaryLight, AppColors.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: active ? null : AppColors.primarySoft,
              border: Border.all(
                color: active
                    ? glowColor.withValues(alpha: 0.7)
                    : AppColors.border,
                width: 1.2,
              ),
              boxShadow: active ? neonGlowShadows(glowColor) : const [],
            ),
            child: Icon(
              icon,
              size: 21,
              color: active ? Colors.white : AppColors.textBlack,
            ),
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
