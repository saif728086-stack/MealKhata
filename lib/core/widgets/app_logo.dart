import 'package:material_ui/material_ui.dart';

import '../constants/app_spacing.dart';

/// Mil Adda logo mark: three ascending bars (light orange, orange,
/// dark) with no background, so it sits directly on the cream
/// app background.
///
/// Abstract identity mark, deliberately unrelated to the app's
/// function. The launcher icon uses the same bars on white,
/// because a home-screen icon needs a background colour.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 84});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'মিল আড্ডা লোগো',
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: const _MilAddaBarsPainter(),
      ),
    );
  }
}

/// Draws the three bars from the original 1024-unit logo geometry,
/// cropped to the bars' bounding box so the mark fills its space.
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
      Color(0xFF292524),
      [Offset(590, 760), Offset(740, 760), Offset(860, 260), Offset(740, 260)],
    ),
  ];

  // Bounding box of the bars in the original geometry, with padding.
  static const double _minX = 180;
  static const double _minY = 210;
  static const double _boxWidth = 730;
  static const double _boxHeight = 600;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _boxWidth;
    final yOffset = (size.height - _boxHeight * scale) / 2;
    Offset map(Offset point) => Offset(
      (point.dx - _minX) * scale,
      yOffset + (point.dy - _minY) * scale,
    );
    for (final (color, points) in _bars) {
      final path = Path()..moveTo(map(points.first).dx, map(points.first).dy);
      for (final point in points.skip(1)) {
        path.lineTo(map(point).dx, map(point).dy);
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
        Text('মিল আড্ডা', style: Theme.of(context).textTheme.displaySmall),
      ],
    );
  }
}
