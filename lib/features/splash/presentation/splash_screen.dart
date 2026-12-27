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
    duration: const Duration(milliseconds: 1500),
  )..forward();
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
    _timer = Timer(const Duration(milliseconds: 1900), () {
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
        final t = _bar(index).value.clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, (1 - t) * 26),
          child: Opacity(
            opacity: t,
            child: Container(
              width: 26,
              height: height * (0.25 + 0.75 * t),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(9),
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
          offset: Offset(0, (1 - t) * 18),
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
            Container(
              width: 208,
              height: 208,
              decoration: const BoxDecoration(
                color: Color(0xFFFFEDD5),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Container(
                  width: 154,
                  height: 154,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 38),
                        child: _riseBar(0, 48, AppColors.primaryLight),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 38),
                        child: _riseBar(1, 74, AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 38),
                        child: _riseBar(2, 104, AppColors.textPrimary),
                      ),
                    ],
                  ),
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
