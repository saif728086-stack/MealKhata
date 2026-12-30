import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../motion.dart';

/// Demo 08 "জেলি গলে যাওয়া" (Rayhan picked it 2026-12-30):
/// the card wobbles like jelly, then melts down — squashing,
/// dripping and fading — while its space collapses so the rows
/// below slide up. Undo runs it backwards with an elastic
/// overshoot, so the card jellies back into place.
///
/// The parent keeps the row in the list and flips [gone]; the
/// real delete still waits out the undo window as before.
/// Animations OFF on the phone: lands instantly, no melt.
class JellyDelete extends StatefulWidget {
  const JellyDelete({super.key, required this.gone, required this.child});

  final bool gone;
  final Widget child;

  @override
  State<JellyDelete> createState() => _JellyDeleteState();
}

class _JellyDeleteState extends State<JellyDelete>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
    reverseDuration: const Duration(milliseconds: 620),
    value: widget.gone ? 1 : 0,
  );

  @override
  void didUpdateWidget(JellyDelete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gone == oldWidget.gone) return;
    if (animationsDisabled(context)) {
      _controller.value = widget.gone ? 1 : 0;
    } else if (widget.gone) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // Elastic undo overshoots past 0; clamp for the melt
        // maths and reuse the overshoot as the jelly bounce.
        // Forward: easeInOut melt. Reverse (undo): elastic
        // regrow with overshoot past the resting size.
        final raw = _controller.status == AnimationStatus.reverse
            ? 1 - Curves.elasticOut.transform(1 - _controller.value)
            : Curves.easeInOut.transform(_controller.value);
        final t = raw.clamp(0.0, 1.0);
        if (t == 0 && raw == 0) return child!;
        final bounce = raw < 0 ? -raw : 0.0;

        // Phase 1 (0–0.3): jelly wobble. Phase 2: melt down.
        final wobble =
            math.sin(t / 0.3 * math.pi * 2) * (t < 0.3 ? 1 - t / 0.3 : 0);
        final melt = ((t - 0.25) / 0.75).clamp(0.0, 1.0);
        final meltCurve = Curves.easeIn.transform(melt);

        final scaleX = 1 + wobble * 0.045 + meltCurve * 0.07 + bounce * 0.35;
        final scaleY =
            (1 - wobble * 0.07) * (1 - meltCurve * 0.96) * (1 + bounce * 0.5);
        final opacity = (1 - meltCurve * 1.15).clamp(0.0, 1.0);
        final heightFactor =
            (1 -
                    Curves.easeInOut.transform(
                      ((t - 0.35) / 0.65).clamp(0.0, 1.0),
                    ) +
                    bounce * 0.6)
                // Never fully zero: a zero-height sliver item
                // gets disposed and undo would pop, not regrow.
                .clamp(0.01, 1.0);
        final blur = meltCurve * 5;

        Widget card = Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..translateByDouble(0, meltCurve * 14, 0, 1)
            ..scaleByDouble(scaleX, scaleY.clamp(0.02, 2), 1, 1),
          child: Opacity(opacity: opacity, child: child),
        );
        if (blur > 0.2) {
          card = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: card,
          );
        }

        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: heightFactor,
            child: IgnorePointer(
              ignoring: widget.gone,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  card,
                  // Melt drips under the card while it liquefies.
                  if (melt > 0.15 && melt < 0.95)
                    for (final (left, size, delay) in [
                      (0.18, 9.0, 0.0),
                      (0.52, 12.0, 0.18),
                      (0.82, 8.0, 0.36),
                    ])
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -4 - meltCurve * 16,
                        child: Align(
                          alignment: Alignment(left * 2 - 1, 0),
                          child: Opacity(
                            opacity: ((melt - delay) * 2).clamp(0.0, 0.75),
                            child: Container(
                              width: size,
                              height: size * (1 + meltCurve * 1.6),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}
