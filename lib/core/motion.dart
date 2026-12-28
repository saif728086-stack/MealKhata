import 'package:material_ui/material_ui.dart';

/// Central motion preference (brother's phone, animations OFF,
/// 2026-12-28): when the system asks for no animations, every
/// animated widget must render its final state immediately —
/// never stuck mid-animation, blank, or shimmering forever.
///
/// The framework only shortens some [AnimationController]s on its
/// own (repeating ones like the skeleton shimmer are preserved),
/// and it reads the platform flag, not [MediaQuery]. So app code
/// checks [MediaQueryData.disableAnimations] through here.
bool animationsDisabled(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [duration] normally, [Duration.zero] when animations are off,
/// so implicit animations (AnimatedContainer, AnimatedSwitcher,
/// AnimatedScale, ...) land on their final value at once.
Duration durationOrZero(BuildContext context, Duration duration) =>
    animationsDisabled(context) ? Duration.zero : duration;

/// Bottom-sheet animation override: instant when animations are
/// off, framework default (null) otherwise.
AnimationStyle? instantSheetAnimationStyle(BuildContext context) =>
    animationsDisabled(context)
    ? const AnimationStyle(
        duration: Duration.zero,
        reverseDuration: Duration.zero,
      )
    : null;

/// [showDialog] that appears in its final state instantly when
/// animations are off. With animations on it is exactly
/// [showDialog], so the normal look never changes.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  if (!animationsDisabled(context)) {
    return showDialog<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: Duration.zero,
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        SafeArea(child: Builder(builder: builder)),
    transitionBuilder: (context, animation, secondaryAnimation, child) => child,
  );
}
