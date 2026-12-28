import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Mil Adda logo mark: the chevron symbol from the launcher icon
/// (orange front chevron over an amber back chevron/triangle),
/// redrawn as vector paths with no background and no name text,
/// so it sits directly on the cream app background.
///
/// The white chevron of the icon becomes an orange gradient and
/// the yellow "A" becomes amber, because white/yellow would wash
/// out on cream. The launcher icon itself keeps the full artwork
/// (symbol + মিল আড্ডা text on orange).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 84});

  /// Width of the square box the (wider than tall) symbol is
  /// fitted into, centred vertically.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'মিল আড্ডা লোগো',
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: const MilAddaChevronPainter(),
      ),
    );
  }
}

/// Draws the symbol in the source artwork's coordinate space
/// (roughly x 120-1130, y 190-840), scaled to fit the box.
class MilAddaChevronPainter extends CustomPainter {
  const MilAddaChevronPainter();

  static const double _minX = 120;
  static const double _minY = 190;
  static const double _boxWidth = 1010;
  static const double _boxHeight = 650;

  // Front (orange) chevron centreline.
  static const Offset _frontStart = Offset(220, 695);
  static const Offset _frontPeak = Offset(445, 290);
  static const Offset _frontEnd = Offset(990, 645);

  // Back (amber) chevron centreline, peak and right leg; its left
  // leg is hidden behind the front chevron and reappears below it
  // as the filled triangle.
  static const Offset _backStart = Offset(660, 375);
  static const Offset _backPeak = Offset(835, 300);
  static const Offset _backEnd = Offset(1015, 605);
  static const List<Offset> _triangle = [
    Offset(525, 490),
    Offset(750, 625),
    Offset(455, 755),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _boxWidth;
    final yOffset = (size.height - _boxHeight * scale) / 2;
    Offset map(Offset point) => Offset(
      (point.dx - _minX) * scale,
      yOffset + (point.dy - _minY) * scale,
    );
    final bounds = Rect.fromLTWH(0, yOffset, size.width, _boxHeight * scale);

    Paint strokePaint(List<Color> colors, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
        stops: colors.length == 3 ? const [0, 0.7, 1] : null,
      ).createShader(bounds);

    Path polyline(List<Offset> points) {
      final path = Path()..moveTo(map(points.first).dx, map(points.first).dy);
      for (final point in points.skip(1)) {
        path.lineTo(map(point).dx, map(point).dy);
      }
      return path;
    }

    final amber = strokePaint(const [
      Color(0xFFFDBA74),
      Color(0xFFF59E0B),
    ], 160);

    // Back chevron, clipped to above the front chevron's diagonal
    // so no amber bump pokes out below it (the triangle below is
    // a separate shape, with a cream gap between them).
    final diagonal = _frontEnd - _frontPeak;
    final normal = Offset(diagonal.dy, -diagonal.dx) / diagonal.distance * 60;
    final clipA = map(_frontPeak + normal);
    final clipB = map(_frontEnd + normal);
    canvas.save();
    canvas.clipPath(
      Path()
        ..moveTo(clipA.dx, clipA.dy)
        ..lineTo(clipB.dx, clipB.dy)
        ..lineTo(
          clipB.dx + size.width,
          clipB.dy + size.width * diagonal.dy / diagonal.dx,
        )
        ..lineTo(size.width + 10, -10)
        ..lineTo(size.width + 10, -10)
        ..lineTo(-10, -10)
        ..close(),
    );
    canvas.drawPath(polyline(const [_backStart, _backPeak, _backEnd]), amber);
    canvas.restore();

    // Amber triangle under the diagonal, corners rounded.
    final trianglePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF59E0B), Color(0xFFF59E0B), Color(0xFFFDBA74)],
        stops: [0, 0.7, 1],
      ).createShader(bounds);
    canvas.drawPath(
      _roundedPolygon(_triangle.map(map).toList(), 34 * scale),
      trianglePaint,
    );

    // Front chevron on top of everything.
    canvas.drawPath(
      polyline(const [_frontStart, _frontPeak, _frontEnd]),
      strokePaint(const [Color(0xFFF97316), Color(0xFFEA580C)], 155),
    );
  }

  Path _roundedPolygon(List<Offset> points, double radius) {
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final corner = points[i];
      final prev = points[(i - 1 + points.length) % points.length];
      final next = points[(i + 1) % points.length];
      Offset inset(Offset toward) {
        final delta = toward - corner;
        final length = math.min(radius, delta.distance / 2);
        return corner + delta / delta.distance * length;
      }

      final start = inset(prev);
      final end = inset(next);
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(corner.dx, corner.dy, end.dx, end.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo only, no app-name text under it (kept under the old name
/// so existing call sites keep working).
class AppLogoWithTitle extends StatelessWidget {
  const AppLogoWithTitle({super.key, this.logoSize = 84});

  final double logoSize;

  @override
  Widget build(BuildContext context) => AppLogo(size: logoSize);
}
