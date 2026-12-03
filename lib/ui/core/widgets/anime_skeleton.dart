import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/anime_layout.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

class AnimeCardSkeleton extends StatelessWidget {
  const AnimeCardSkeleton({super.key, this.dense = false});
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = AnimeCardMetrics.forContext(
          context,
          constraints.maxWidth,
          dense: dense,
        );
        final titleSize = MediaQuery.textScalerOf(context)
            .scale(metrics.titleSize);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SkeletonBox(borderRadius: 16),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: SkeletonBox(width: 54, height: 18, borderRadius: 9),
                  ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: SkeletonBox(width: 30, height: 18, borderRadius: 9),
                  ),
                ],
              ),
            ),
            SizedBox(height: metrics.gap),
            SizedBox(
              height: titleSize * 2.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  SkeletonBox(height: titleSize * 0.75, borderRadius: 4),
                  SkeletonLine(fraction: 0.68, height: titleSize * 0.75),
                ],
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: metrics.metaHeight(context),
              child: Row(
                children: [
                  SkeletonBox(
                    width: metrics.metaSize,
                    height: metrics.metaSize,
                    borderRadius: 6,
                  ),
                  const SizedBox(width: 5),
                  SkeletonBox(
                    width: 22,
                    height: metrics.metaSize * 0.8,
                    borderRadius: 4,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SkeletonLine(
                      fraction: 0.8,
                      height: metrics.metaSize * 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class AnimeListTileSkeleton extends StatelessWidget {
  const AnimeListTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final metrics = AnimeListMetrics.forContext(
        context,
        constraints.maxWidth,
      );
      final scaler = MediaQuery.textScalerOf(context);
      return Container(
        padding: EdgeInsets.all(metrics.padding),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            SkeletonBox(
              width: metrics.posterWidth,
              height: metrics.posterWidth * 1.5,
              borderRadius: 10,
            ),
            SizedBox(width: metrics.gap),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: scaler.scale(metrics.titleSize) * 2.4,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SkeletonLine(
                          fraction: 0.8,
                          height: scaler.scale(metrics.titleSize) * 0.7,
                        ),
                        SkeletonLine(
                          fraction: 0.56,
                          height: scaler.scale(metrics.titleSize) * 0.7,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    height: scaler.scale(metrics.metaSize) * 1.55,
                    child: Row(
                      children: [
                        SkeletonBox(
                          width: metrics.metaSize + 2,
                          height: metrics.metaSize + 2,
                          borderRadius: 7,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: SkeletonLine(
                            fraction: 0.64,
                            height: scaler.scale(metrics.metaSize) * 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.4,
                      child: SkeletonBox(
                        height: scaler.scale(metrics.statusSize) * 1.3 + 8,
                        borderRadius: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SkeletonBox(
              width: metrics.iconSize,
              height: metrics.iconSize,
              borderRadius: 10,
            ),
          ],
        ),
      );
    },
  );
}
