import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';

/// Animated splash (cream style chosen by Rayhan): the three logo
/// bars rise one by one, then the name and tagline fade up.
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
  late final List<Animation<double>> _barAnimations = [
    for (var index = 0; index < 3; index++)
      CurvedAnimation(
        parent: _controller,
        curve: Interval(
          0.05 + index * 0.16,
          0.47 + index * 0.16,
          curve: Curves.easeOutBack,
        ),
      ),
  ];
  late final Animation<double> _circleFade = _makeFade(0);
  late final Animation<double> _nameFade = _makeFade(0.45);
  late final Animation<double> _taglineFade = _makeFade(0.62);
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
        transitionDuration: const Duration(milliseconds: 450),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        opaque: false,
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _timers.add(
        Timer(const Duration(milliseconds: 150), () {
          if (mounted) _controller.forward();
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

  Widget _riseBar(int index, double height, Color color) {
    final animation = _barAnimations[index];
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        return Transform.translate(
          offset: Offset(0, (1 - t.clamp(0.0, 1.0)) * 46),
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.diagonal3Values(1, t.clamp(0.02, 1.25), 1),
            child: Container(
              width: 24,
              height: height,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
        );
      },
    );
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 52),
                      child: _riseBar(0, 42, AppColors.primaryLight),
                    ),
                    const SizedBox(width: 9),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 52),
                      child: _riseBar(1, 66, AppColors.primary),
                    ),
                    const SizedBox(width: 9),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 52),
                      child: _riseBar(2, 92, AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 34),
            _fadeUp(
              _nameFade,
              const Text(
                'মিল আড্ডা',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _fadeUp(
              _taglineFade,
              const Text(
                'হিসাব সহজ, মেস নিশ্চিন্ত',
                style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 90),
            _fadeUp(
              _progressFade,
              SizedBox(
                width: 90,
                height: 5,
                child: LinearProgressIndicator(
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
