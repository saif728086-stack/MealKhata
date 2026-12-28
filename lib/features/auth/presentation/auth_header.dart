import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/widgets.dart';

/// Scenic cream/orange header for login and register: sun, layered
/// hills, little houses and trees, with the three-bar logo in a
/// white circle. Drawn with CustomPaint — no image assets.
class AuthScenicHeader extends StatelessWidget {
  const AuthScenicHeader({super.key, this.height = 230});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _ScenicPainter()),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.28),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Center(child: AppLogo(size: 58)),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'মিল আড্ডা',
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                    ),
                  ),
                  const Text(
                    'হিসাব সহজ, মেস নিশ্চিন্ত',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScenicPainter extends CustomPainter {
  const _ScenicPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Cream sky.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFFFF1E6),
    );

    // Sun with soft halo, top right.
    final sun = Offset(w * 0.84, h * 0.24);
    canvas.drawCircle(
      sun,
      52,
      Paint()..color = AppColors.primaryLight.withValues(alpha: 0.35),
    );
    canvas.drawCircle(sun, 32, Paint()..color = const Color(0xFFFDBA74));
    canvas.drawCircle(sun, 22, Paint()..color = AppColors.primary);

    // Clouds.
    final cloudPaint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    for (final (cx, cy, s) in [
      (0.16, 0.20, 1.0),
      (0.62, 0.13, 0.7),
      (0.36, 0.32, 0.55),
    ]) {
      final c = Offset(w * cx, h * cy);
      canvas.drawCircle(c, 16 * s, cloudPaint);
      canvas.drawCircle(c + Offset(18 * s, 3 * s), 12 * s, cloudPaint);
      canvas.drawCircle(c + Offset(-18 * s, 4 * s), 11 * s, cloudPaint);
    }

    // Layered hills.
    void hill(double baseY, double amp, Color color) {
      final path = Path()
        ..moveTo(0, h)
        ..lineTo(0, baseY)
        ..quadraticBezierTo(w * 0.28, baseY - amp, w * 0.55, baseY)
        ..quadraticBezierTo(w * 0.8, baseY + amp * 0.6, w, baseY - amp * 0.4)
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    hill(h * 0.78, 34, const Color(0xFFFFD9B8));
    hill(h * 0.88, 26, const Color(0xFFFDBA74));
    hill(h * 0.97, 18, AppColors.primary.withValues(alpha: 0.75));

    // Little houses on the hills.
    void house(double x, double y, double s, Color roof) {
      final body = Paint()..color = Colors.white;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 34 * s, 26 * s),
          Radius.circular(4 * s),
        ),
        body,
      );
      final roofPath = Path()
        ..moveTo(x - 5 * s, y + 2 * s)
        ..lineTo(x + 17 * s, y - 15 * s)
        ..lineTo(x + 39 * s, y + 2 * s)
        ..close();
      canvas.drawPath(roofPath, Paint()..color = roof);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 13 * s, y + 11 * s, 8 * s, 15 * s),
          Radius.circular(3 * s),
        ),
        Paint()..color = const Color(0xFF292524),
      );
      canvas.drawCircle(
        Offset(x + 8 * s, y + 9 * s),
        3.4 * s,
        Paint()..color = const Color(0xFFFDE68A),
      );
    }

    house(w * 0.07, h * 0.70, 0.9, AppColors.primaryDark);
    house(w * 0.82, h * 0.74, 0.75, const Color(0xFF292524));

    // Trees: trunk + round canopy.
    void tree(double x, double y, double s) {
      canvas.drawRect(
        Rect.fromLTWH(x - 2 * s, y, 4 * s, 16 * s),
        Paint()..color = const Color(0xFF92400E),
      );
      canvas.drawCircle(
        Offset(x, y - 8 * s),
        13 * s,
        Paint()..color = const Color(0xFF16A34A),
      );
      canvas.drawCircle(
        Offset(x - 9 * s, y - 2 * s),
        9 * s,
        Paint()..color = const Color(0xFF22C55E),
      );
      canvas.drawCircle(
        Offset(x + 9 * s, y - 2 * s),
        9 * s,
        Paint()..color = const Color(0xFF15803D),
      );
    }

    tree(w * 0.24, h * 0.82, 0.9);
    tree(w * 0.72, h * 0.86, 0.75);
    tree(w * 0.94, h * 0.88, 0.65);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "Google দিয়ে চালিয়ে যান" button. Google login is not connected
/// yet (Rayhan excluded it earlier; connecting needs his Google
/// project setup), so tapping explains that elegantly instead of
/// pretending to work.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, this.enabled = true});

  final bool enabled;

  Future<void> _showComingSoon(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _GoogleG(size: 46),
            const SizedBox(height: 16),
            const Text(
              'Google login শীঘ্রই যুক্ত হচ্ছে',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textBlack,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'আপাতত email দিয়ে login করুন।',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'ঠিক আছে',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      enabled: enabled,
      child: OutlinedButton(
        onPressed: enabled ? () => _showComingSoon(context) : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.textBlack,
          side: const BorderSide(color: AppColors.border),
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _GoogleG(size: 22),
            SizedBox(width: 12),
            Flexible(
              child: Text(
                'Google দিয়ে চালিয়ে যান',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Google "G" in the four brand colours, drawn from the official
/// G shape paths (48x48 grid) so it looks like the real logo even
/// at button size.
class _GoogleG extends StatelessWidget {
  const _GoogleG({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _GoogleGPainter(),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  // Official Google "G" paths on a 48x48 grid.
  static const _yellow =
      'M43.611 20.083H42V20H24v8h11.303c-1.649 4.657-6.08 8-11.303 8'
      '-6.627 0-12-5.373-12-12s5.373-12 12-12c3.059 0 5.842 1.154 '
      '7.961 3.039l5.657-5.657C34.046 6.053 29.268 4 24 4 12.955 4 4 '
      '12.955 4 24s8.955 20 20 20 20-8.955 20-20c0-1.341-.138-2.65'
      '-.389-3.917z';
  static const _red =
      'M6.306 14.691l6.571 4.819C14.655 15.108 18.961 12 24 12c3.059 0 '
      '5.842 1.154 7.961 3.039l5.657-5.657C34.046 6.053 29.268 4 24 4 '
      '16.318 4 9.656 8.337 6.306 14.691z';
  static const _green =
      'M24 44c5.166 0 9.86-1.977 13.409-5.192l-6.19-5.238C29.211 '
      '35.091 26.715 36 24 36c-5.202 0-9.619-3.317-11.283-7.946'
      'l-6.522 5.025C9.505 39.556 16.227 44 24 44z';
  static const _blue =
      'M43.611 20.083H42V20H24v8h11.303c-1.649 4.657-6.08 8-11.303 8'
      '-2.712 0-5.244-.806-7.336-2.198l-6.522 5.025C9.505 39.556 '
      '16.227 44 24 44c11.045 0 20-8.955 20-20 0-1.341-.138-2.65'
      '-.389-3.917z';

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    void draw(String data, Color color) {
      canvas.drawPath(
        _parseSvgPath(data),
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      );
    }

    draw(_yellow, const Color(0xFFFBBC05));
    draw(_red, const Color(0xFFEA4335));
    draw(_green, const Color(0xFF34A853));
    draw(_blue, const Color(0xFF4285F4));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Minimal SVG path parser for the logo paths above
/// (M/m, L/l, H/h, V/v, C/c, S/s, Z/z).
Path _parseSvgPath(String data) {
  final path = Path();
  final tokens = RegExp(
    r'[MLHVC Smlhvcs zZ]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?'.replaceAll(
      ' ',
      '',
    ),
  ).allMatches(data).map((m) => m.group(0)!).toList();
  var i = 0;
  var command = '';
  var current = Offset.zero;
  var start = Offset.zero;
  Offset? lastControl;

  double next() => double.parse(tokens[i++]);
  bool hasNumber() =>
      i < tokens.length && !RegExp(r'^[A-Za-z]$').hasMatch(tokens[i]);

  while (i < tokens.length) {
    if (RegExp(r'^[A-Za-z]$').hasMatch(tokens[i])) {
      command = tokens[i++];
      if (command == 'Z' || command == 'z') {
        path.close();
        current = start;
        lastControl = null;
        continue;
      }
    }
    final relative = command == command.toLowerCase();
    Offset point(double x, double y) =>
        relative ? current + Offset(x, y) : Offset(x, y);
    switch (command.toUpperCase()) {
      case 'M':
        current = point(next(), next());
        start = current;
        path.moveTo(current.dx, current.dy);
        lastControl = null;
        // Further coordinate pairs are implicit line-to.
        command = relative ? 'l' : 'L';
      case 'L':
        current = point(next(), next());
        path.lineTo(current.dx, current.dy);
        lastControl = null;
      case 'H':
        final x = next();
        current = Offset(relative ? current.dx + x : x, current.dy);
        path.lineTo(current.dx, current.dy);
        lastControl = null;
      case 'V':
        final y = next();
        current = Offset(current.dx, relative ? current.dy + y : y);
        path.lineTo(current.dx, current.dy);
        lastControl = null;
      case 'C':
        final c1 = point(next(), next());
        final c2 = point(next(), next());
        final end = point(next(), next());
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        lastControl = c2;
        current = end;
      case 'S':
        final c1 = lastControl == null ? current : current * 2 - lastControl;
        final c2 = point(next(), next());
        final end = point(next(), next());
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        lastControl = c2;
        current = end;
      default:
        i++;
    }
    if (!hasNumber()) command = '';
  }
  return path;
}

/// "অথবা" divider between Google and email login.
class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: AppColors.border)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'অথবা',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(child: Divider(color: AppColors.border)),
      ],
    );
  }
}
