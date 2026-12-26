import 'package:material_ui/material_ui.dart';

import '../constants/app_spacing.dart';

/// MilAdda logo mark: three ascending bars (light orange, orange,
/// cream) on a dark rounded square.
///
/// Abstract identity mark, deliberately unrelated to the app's
/// function. Matches the launcher icon.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'মিলআড্ডা লোগো',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.215),
        child: CustomPaint(
          size: Size.square(size),
          painter: const _MilAddaBarsPainter(),
        ),
      ),
    );
  }
}

/// Draws the three bars using the original 1024-unit logo geometry.
class _MilAddaBarsPainter extends CustomPainter {
  const _MilAddaBarsPainter();

  static const List<(Color, List<Offset>)> _bars = [
    (
      Color(0xFFFDBA74),
      [Offset(230, 760), Offset(380, 760), Offset(500, 440), Offset(380, 440)],
    ),
    (
      Color(0xFFF97316),
      [Offset(410, 760), Offset(560, 760), Offset(680, 350), Offset(560, 350)],
    ),
    (
      Color(0xFFFFF7ED),
      [Offset(590, 760), Offset(740, 760), Offset(860, 260), Offset(740, 260)],
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF141210),
    );
    final scale = size.width / 1024;
    for (final (color, points) in _bars) {
      final path = Path()
        ..moveTo(points.first.dx * scale, points.first.dy * scale);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx * scale, point.dy * scale);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo with the Bengali app name under it, for auth screens.
class AppLogoWithTitle extends StatelessWidget {
  const AppLogoWithTitle({super.key, this.logoSize = 84});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: logoSize),
        const SizedBox(height: AppSpacing.lg),
        Text('মিলআড্ডা', style: Theme.of(context).textTheme.displaySmall),
      ],
    );
  }
}
