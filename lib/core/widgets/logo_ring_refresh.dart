import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import 'logo_symbol_data.dart';

/// Pull-to-refresh with the Mil Adda logo inside a
/// yellow-to-orange gradient ring (Rayhan's pick,
/// 2026-12-30). Replaces the plain spinner everywhere.
///
/// Pulling draws the ring around the logo; past the
/// threshold and released, [onRefresh] runs while the
/// ring spins, then the badge slides away.
class LogoRingRefreshIndicator extends StatefulWidget {
  const LogoRingRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<LogoRingRefreshIndicator> createState() =>
      _LogoRingRefreshIndicatorState();
}

class _LogoRingRefreshIndicatorState extends State<LogoRingRefreshIndicator>
    with TickerProviderStateMixin {
  static const double _threshold = 72;

  /// Content shift while refreshing: badge (56) + gaps.
  static const double _maxShift = 68;

  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Smooths the raw pull value. Overscroll deltas arrive
  /// unevenly (big, small, big), and feeding them straight
  /// into the badge position/scale made the badge jump and
  /// shake. The display value eases toward the target every
  /// frame instead, so motion is steady.
  late final Ticker _smoother = createTicker(_onSmoothTick);

  double _targetPull = 0;
  double _displayPull = 0;
  bool _refreshing = false;

  @override
  void dispose() {
    _spin.dispose();
    _smoother.dispose();
    super.dispose();
  }

  void _onSmoothTick(Duration _) {
    final diff = _targetPull - _displayPull;
    if (diff.abs() < 0.4) {
      if (_displayPull != _targetPull) {
        setState(() => _displayPull = _targetPull);
      }
      _smoother.stop();
      if (_targetPull == 0) _spin.stop();
      return;
    }
    setState(() => _displayPull += diff * 0.32);
  }

  void _setTargetPull(double value) {
    final next = value.clamp(0.0, _threshold * 1.6);
    if (next == _targetPull) return;
    _targetPull = next;
    if (!_smoother.isActive) _smoother.start();
  }

  bool _onNotification(ScrollNotification notification) {
    if (_refreshing) return false;
    if (notification is OverscrollNotification) {
      // Android clamping: pulling past the top reports
      // negative overscroll instead of negative pixels.
      if (notification.overscroll < 0 &&
          notification.metrics.pixels <=
              notification.metrics.minScrollExtent + 1) {
        _setTargetPull(_targetPull - notification.overscroll);
      }
    } else if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      if (metrics.pixels < metrics.minScrollExtent) {
        _setTargetPull(metrics.minScrollExtent - metrics.pixels);
      } else if (_targetPull > 0 &&
          metrics.pixels > metrics.minScrollExtent + 4) {
        _setTargetPull(0);
      }
    } else if (notification is ScrollEndNotification) {
      if (_targetPull >= _threshold) {
        _startRefresh();
      } else if (_targetPull > 0) {
        _setTargetPull(0);
      }
    }
    return false;
  }

  Future<void> _startRefresh() async {
    setState(() => _refreshing = true);
    _setTargetPull(_threshold);
    _spin.repeat();
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
        _setTargetPull(0);
      } else {
        _spin.stop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_displayPull / _threshold).clamp(0.0, 1.0);
    final show = _displayPull > 2 || _refreshing;
    final shift = (_displayPull * _maxShift / _threshold).clamp(0.0, _maxShift);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        // bKash-style: content moves down with the pull,
        // leaving the top gap for the logo badge, then
        // slides back up when refreshing finishes. The
        // shift uses the smoothed pull, never raw deltas.
        ClipRect(
          child: Transform.translate(
            offset: Offset(0, shift),
            child: RepaintBoundary(
              child: ScrollConfiguration(
                // No Android overscroll stretch/glow on top
                // of our own indicator.
                behavior: ScrollConfiguration.of(context)
                    .copyWith(overscroll: false),
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onNotification,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
        if (show)
          Positioned(
            // Fixed spot, fixed size: the badge itself never
            // moves or rescales while loading, only the ring
            // spins. That is what keeps it from jumping.
            top: 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Opacity(
                  opacity: progress,
                  child: _LogoRingBadge(
                    progress: _refreshing ? null : progress,
                    spin: _spin,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Decoded once: decoding inside build gave the image a
/// new identity every frame, so it re-decoded and flickered.
final _logoBytes = base64Decode(logoSymbolPngBase64);

/// White circle, logo fitted whole inside (never cut),
/// gradient ring drawn around it.
class _LogoRingBadge extends StatelessWidget {
  const _LogoRingBadge({required this.progress, required this.spin});

  /// 0..1 while pulling; null while refreshing (spinning).
  final double? progress;
  final Animation<double> spin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            // Wide logo: generous side padding so both
            // ends stay inside the circle.
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Image.memory(
              _logoBytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
          AnimatedBuilder(
            animation: spin,
            builder: (context, _) => CustomPaint(
              size: const Size.square(56),
              painter: _GradientRingPainter(
                progress: progress,
                rotation: spin.value * math.pi * 2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  const _GradientRingPainter({required this.progress, required this.rotation});

  final double? progress;
  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final ringRect = rect.deflate(3);
    // Track.
    canvas.drawArc(
      ringRect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = AppColors.primarySoft,
    );
    // Yellow -> orange gradient arc.
    final sweep = progress == null ? math.pi * 1.5 : math.pi * 2 * progress!;
    if (sweep <= 0) return;
    canvas.drawArc(
      ringRect,
      -math.pi / 2 + (progress == null ? rotation : 0),
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [
            Color(0xFFFFC400), // হলুদ
            Color(0xFFFF8A00),
            Color(0xFFFF6E00), // কমলা
            Color(0xFFFFC400),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _GradientRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.rotation != rotation;
}

/// bKash-style loading: logo in the middle, yellow-orange
/// gradient ring spinning around it. No plain spinner.
class LogoRingLoading extends StatefulWidget {
  const LogoRingLoading({super.key, this.size = 76});

  final double size;

  @override
  State<LogoRingLoading> createState() => _LogoRingLoadingState();
}

class _LogoRingLoadingState extends State<LogoRingLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'লোড হচ্ছে',
      child: SizedBox.square(
        dimension: widget.size,
        child: FittedBox(child: _LogoRingBadge(progress: null, spin: _spin)),
      ),
    );
  }
}
