import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../unread_counts.dart';

/// Small round numeric badge (never a bare dot, never a
/// long pill — Rayhan, 2026-12-31): a fixed 20px circle
/// whatever the count. Chat caps its label at 9+ so the
/// circle stays compact; other badges show up to 99+,
/// scaled down to fit the same circle.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, this.capAtNine = false});

  final int count;
  final bool capAtNine;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: AppColors.error,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            UnreadCounts.badgeLabel(count, capAtNine: capAtNine),
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}
