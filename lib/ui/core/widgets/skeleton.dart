import 'dart:math' as math;

import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/skeleton_surface.dart';
import 'package:material_ui/material_ui.dart';

export 'package:anishka/ui/core/widgets/skeleton_surface.dart'
    show SkeletonBox, SkeletonRegion;

int skeletonItemCount(
  double available,
  double itemExtent, {
  double spacing = 0,
}) => math.max(
  1,
  ((math.max(0, available) + spacing) / (itemExtent + spacing)).ceil(),
);

/// Fill the remaining viewport with complete rows instead of a fixed count.
class SliverSkeletonList extends StatelessWidget {
  const SliverSkeletonList({
    super.key,
    required this.itemExtent,
    required this.itemBuilder,
    this.spacing = 10,
    this.count,
  });
  final double itemExtent;
  final IndexedWidgetBuilder itemBuilder;
  final double spacing;
  final int? count;

  @override
  Widget build(BuildContext context) => SkeletonRegion.sliver(
    child: SliverLayoutBuilder(
      builder: (context, constraints) => SliverList.separated(
        itemCount:
            count ??
            skeletonItemCount(
              constraints.remainingPaintExtent,
              itemExtent,
              spacing: spacing,
            ),
        separatorBuilder: (context, index) => SizedBox(height: spacing),
        itemBuilder: (context, index) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: itemExtent),
          child: itemBuilder(context, index),
        ),
      ),
    ),
  );
}

class SkeletonLine extends StatelessWidget {
  const SkeletonLine({super.key, this.fraction = 1, this.height = 11});
  final double fraction;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: fraction,
    alignment: Alignment.centerLeft,
    child: SkeletonBox(height: height, borderRadius: 4),
  );
}

class SkeletonRow extends StatelessWidget {
  const SkeletonRow({
    super.key,
    this.posterWidth = 58,
    this.avatar = false,
    this.description = false,
  });
  final double posterWidth;
  final bool avatar;
  final bool description;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        SkeletonBox(
          width: posterWidth,
          height: avatar ? posterWidth : posterWidth * 1.5,
          borderRadius: avatar ? 14 : 10,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonLine(
                fraction: 0.78,
                height: MediaQuery.textScalerOf(context).scale(12),
              ),
              const SizedBox(height: 8),
              SkeletonLine(
                fraction: 0.48,
                height: MediaQuery.textScalerOf(context).scale(9),
              ),
              if (avatar || description) ...[
                const SizedBox(height: 9),
                const SkeletonLine(fraction: 0.62, height: 8),
              ],
              if (description) ...[
                const SizedBox(height: 7),
                const SkeletonLine(fraction: 0.92, height: 8),
                const SizedBox(height: 7),
                const SkeletonLine(fraction: 0.7, height: 8),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        const SkeletonBox(width: 18, height: 18, borderRadius: 9),
      ],
    ),
  );
}

class SkeletonRail extends StatelessWidget {
  const SkeletonRail({
    super.key,
    required this.itemWidth,
    required this.height,
    required this.itemBuilder,
    this.spacing = 10,
  });
  final double itemWidth;
  final double height;
  final double spacing;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    child: SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: skeletonItemCount(
            constraints.maxWidth,
            itemWidth,
            spacing: spacing,
          ),
          separatorBuilder: (context, index) => SizedBox(width: spacing),
          itemBuilder: (context, index) =>
              SizedBox(width: itemWidth, child: itemBuilder(context, index)),
        ),
      ),
    ),
  );
}

class SectionHeaderSkeleton extends StatelessWidget {
  const SectionHeaderSkeleton({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SkeletonBox(width: 3, height: compact ? 16 : 22, borderRadius: 2),
      const SizedBox(width: 11),
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 260 : 340),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonLine(
                  fraction: 0.68,
                  height: MediaQuery.textScalerOf(context)
                      .scale(compact ? 16 : 21),
                ),
                const SizedBox(height: 7),
                const SkeletonLine(fraction: 0.72, height: 10),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(width: 16),
      const SkeletonBox(width: 48, height: 48, borderRadius: 24),
    ],
  );
}
