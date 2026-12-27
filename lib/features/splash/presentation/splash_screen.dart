import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';

/// Animated splash (cream style chosen by Rayhan): the three logo
/// bars rise one by one, then the name and tagline fade up.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.nextRoute});

  final String nextRoute;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  Timer? _timer;

  Animation<double> _bar(int index) {
    final start = 0.05 + index * 0.16;
    return CurvedAnimation(
      parent: _controller,
      curve: Interval(start, start + 0.42, curve: Curves.easeOutBack),
    );
  }

  Animation<double> _fade(double start) => CurvedAnimation(
    parent: _controller,
    curve: Interval(start, 1, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _timer = Timer(const Duration(milliseconds: 150), () {
        if (mounted) _controller.forward();
      });
    });
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        Timer(const Duration(milliseconds: 250), () {
          if (mounted) {
            Navigator.of(context).pushReplacementNamed(widget.nextRoute);
          }
        });
      }
    });
    _timer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        Navigator.of(context).pushReplacementNamed(widget.nextRoute);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _riseBar(int index, double height, Color color) {
    return AnimatedBuilder(
      animation: _bar(index),
      builder: (context, child) {
        final t = _bar(index).value;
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

  Widget _fadeUp(double start, Widget child) {
    return AnimatedBuilder(
      animation: _fade(start),
      builder: (context, _) {
        final t = _fade(start).value;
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
              animation: _fade(0),
              builder: (context, child) {
                final t = Curves.easeOutBack.transform(
                  _fade(0).value.clamp(0.0, 1.0),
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
              0.45,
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
              0.62,
              const Text(
                'হিসাব সহজ, মেস নিশ্চিন্ত',
                style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 90),
            _fadeUp(
              0.75,
              SizedBox(
                width: 90,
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
