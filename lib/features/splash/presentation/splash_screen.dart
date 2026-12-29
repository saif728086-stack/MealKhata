import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/motion.dart';
import '../../../core/widgets/app_logo.dart';

/// Animated splash (cream style chosen by Rayhan): the chevron
/// logo symbol scales in inside its circle, then the `miladda`
/// wordmark (black `mil`, orange `adda`, orange underline) and
/// the smaller tagline fade up under it.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.nextRoute, this.nextBuilder});

  final String nextRoute;

  /// Builds the next screen so splash can cross-fade into it
  /// instead of the default page transition jump.
  final WidgetBuilder? nextBuilder;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  final List<Timer> _timers = [];
  bool _navigated = false;

  // Animations are created once for the life of the splash,
  // not rebuilt on every frame.
  late final Animation<double> _circleFade = _makeFade(0);
  late final Animation<double> _wordmarkFade = _makeFade(0.3);
  late final Animation<double> _taglineFade = _makeFade(0.45);
  late final Animation<double> _progressFade = _makeFade(0.75);

  Animation<double> _makeFade(double start) => CurvedAnimation(
    parent: _controller,
    curve: Interval(start, 1, curve: Curves.easeOut),
  );

  Animation<double>? _routeAnimation;
  Animation<double>? _routeScaleAnimation;
  Animation<double>? _routeFadeAnimation;

  void _goNext() {
    if (_navigated || !mounted) return;
    _navigated = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    final builder = widget.nextBuilder;
    if (builder == null) {
      Navigator.of(context).pushReplacementNamed(widget.nextRoute);
      return;
    }
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        settings: RouteSettings(name: widget.nextRoute),
        transitionDuration: durationOrZero(
          context,
          const Duration(milliseconds: 450),
        ),
        reverseTransitionDuration: durationOrZero(
          context,
          const Duration(milliseconds: 300),
        ),
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (animationsDisabled(context)) return child;
          if (_routeAnimation != animation) {
            _routeAnimation = animation;
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOut,
            );
            _routeScaleAnimation = Tween<double>(
              begin: 0.99,
              end: 1,
            ).animate(curved);
            _routeFadeAnimation = curved;
          }
          return FadeTransition(
            opacity: _routeFadeAnimation!,
            child: ScaleTransition(scale: _routeScaleAnimation!, child: child),
          );
        },
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (animationsDisabled(context) &&
        _controller.status != AnimationStatus.completed) {
      // Animations OFF: jump straight to the final frame (logo,
      // wordmark and tagline fully visible) instead of sitting on a
      // blank first frame. The completed listener then moves on
      // after its short hold, same as the animated path.
      _controller.value = 1;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _timers.add(
        Timer(const Duration(milliseconds: 150), () {
          if (mounted && !animationsDisabled(context)) {
            _controller.forward();
          }
        }),
      );
    });
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _timers.add(Timer(const Duration(milliseconds: 250), _goNext));
      }
    });
    // Safety net only; _goNext guard prevents double navigation.
    _timers.add(Timer(const Duration(milliseconds: 2800), _goNext));
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _controller.dispose();
    super.dispose();
  }

  Widget _fadeUp(Animation<double> animation, Widget child) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return Transform.translate(
          offset: Offset(0, (1 - t) * 42),
          child: Opacity(opacity: t, child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _circleFade,
              builder: (context, child) {
                final t = Curves.easeOutBack.transform(
                  _circleFade.value.clamp(0.0, 1.0),
                );
                return Transform.scale(scale: 0.35 + 0.65 * t, child: child);
              },
              child: Container(
                width: 190,
                height: 190,
                decoration: const BoxDecoration(
                  color: Color(0xFFFFEDD5),
                  shape: BoxShape.circle,
                ),
                child: const Center(child: AppLogo(size: 138)),
              ),
            ),
            const SizedBox(height: 30),
            _fadeUp(
              _wordmarkFade,
              // IntrinsicWidth so the orange underline spans
              // exactly the wordmark, as in the demo.
              IntrinsicWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'mil',
                            style: TextStyle(color: AppColors.textBlack),
                          ),
                          TextSpan(
                            text: 'adda',
                            style: TextStyle(color: AppColors.primary),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(height: 4, color: AppColors.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _fadeUp(
              _taglineFade,
              const Text(
                'হিসাব সহজ, মেস নিশ্চিন্ত',
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 64),
            _fadeUp(
              _progressFade,
              SizedBox(
                width: 90,
                height: 5,
                child: LinearProgressIndicator(
                  // Indeterminate spinner would keep animating
                  // even with animations OFF; show it full/static.
                  value: animationsDisabled(context) ? 1 : null,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: const Color(0xFFFFEDD5),
                  color: AppColors.primaryLight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
