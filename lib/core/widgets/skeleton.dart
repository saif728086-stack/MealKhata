import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';

/// Shimmer skeleton placeholders (Rayhan): cream/grey blocks that
/// match the real layout while data loads, instead of a spinner
/// or a flashing empty state.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 14,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1 + 2 * t, 0),
              end: Alignment(1 + 2 * t, 0),
              colors: const [
                Color(0xFFF0E2D4),
                Color(0xFFFFF8F2),
                Color(0xFFF0E2D4),
              ],
              stops: const [0, 0.5, 1],
            ),
          ),
        );
      },
    );
  }
}

/// Skeleton matching the dashboard: month pills, main summary
/// card, আমার হিসাব card, quick action circles.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            SkeletonBox(width: 120, height: 30, radius: 18),
            SizedBox(width: 10),
            SkeletonBox(width: 84, height: 30, radius: 18),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SkeletonBox(width: 26, height: 26, radius: 9),
                  SizedBox(width: 9),
                  SkeletonBox(width: 110, height: 16),
                  Spacer(),
                  SkeletonBox(width: 84, height: 84, radius: 20),
                ],
              ),
              SizedBox(height: 6),
              SkeletonBox(width: 150, height: 30),
              SizedBox(height: 8),
              SkeletonBox(width: 80, height: 13),
              SizedBox(height: 14),
              SkeletonBox(height: 54, radius: 18),
              SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: SkeletonBox(height: 34)),
                  SizedBox(width: 12),
                  Expanded(child: SkeletonBox(height: 34)),
                  SizedBox(width: 12),
                  Expanded(child: SkeletonBox(height: 34)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 80, height: 13),
                    SizedBox(height: 8),
                    SkeletonBox(width: 120, height: 26),
                    SizedBox(height: 10),
                    SkeletonBox(width: 150, height: 24, radius: 16),
                  ],
                ),
              ),
              SkeletonBox(width: 60, height: 60, radius: 30),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SkeletonBox(width: 110, height: 16),
        const SizedBox(height: 10),
        const Row(
          children: [
            SkeletonBox(width: 56, height: 56, radius: 28),
            SizedBox(width: 14),
            SkeletonBox(width: 56, height: 56, radius: 28),
            SizedBox(width: 14),
            SkeletonBox(width: 56, height: 56, radius: 28),
            SizedBox(width: 14),
            SkeletonBox(width: 56, height: 56, radius: 28),
          ],
        ),
      ],
    );
  }
}

/// Skeleton list of cards for history / detailed / members.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < count; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              children: [
                SkeletonBox(width: 42, height: 42, radius: 21),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 130, height: 15),
                      SizedBox(height: 8),
                      SkeletonBox(width: 90, height: 12),
                    ],
                  ),
                ),
                SkeletonBox(width: 64, height: 16),
              ],
            ),
          ),
      ],
    );
  }
}
