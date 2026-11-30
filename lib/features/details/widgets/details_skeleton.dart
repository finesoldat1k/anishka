import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/layout.dart';
import '../../../ui/widgets/anime_card.dart';
import '../../../ui/widgets/skeleton.dart';

/// Mirrors the poster/title/actions header and every section that arrives later.
class DetailsSkeleton extends StatelessWidget {
  const DetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final padding = pagePadding(width);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SkeletonLine(fraction: 0.28, height: 9),
        const SizedBox(height: 12),
        SkeletonLine(fraction: 0.92, height: (compact ? 24 : 40) * scale),
        const SizedBox(height: 8),
        SkeletonLine(fraction: 0.66, height: (compact ? 24 : 40) * scale),
        const SizedBox(height: 12),
        const SkeletonLine(fraction: 0.45, height: 11),
        const SizedBox(height: 14),
        const SkeletonLine(fraction: 0.7, height: 11),
      ],
    );
    final actions = compact
        ? const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonBox(height: 49, borderRadius: 14),
              SizedBox(height: 9),
              Row(
                children: [
                  Expanded(child: SkeletonBox(height: 49, borderRadius: 14)),
                  SizedBox(width: 9),
                  Expanded(child: SkeletonBox(height: 49, borderRadius: 14)),
                ],
              ),
            ],
          )
        : const Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SkeletonBox(width: 170, height: 49, borderRadius: 14),
              SkeletonBox(width: 140, height: 49, borderRadius: 14),
              SkeletonBox(width: 152, height: 49, borderRadius: 14),
            ],
          );
    final cardWidth = compact ? 138.0 : 156.0;
    final stillHeight = compact ? 118.0 : 172.0;

    return SkeletonRegion(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: AppColors.backgroundLift,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 1280,
                    minHeight: compact ? 0 : 480,
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      MediaQuery.paddingOf(context).top + (compact ? 78 : 104),
                      padding,
                      compact ? 32 : 48,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(
                              width: compact ? 96 : 196,
                              height: compact ? 144 : 294,
                              borderRadius: 14,
                            ),
                            SizedBox(width: compact ? 16 : 28),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  heading,
                                  if (!compact) ...[
                                    const SizedBox(height: 24),
                                    actions,
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (compact) ...[const SizedBox(height: 22), actions],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(padding, 28, padding, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var index = 0;
                        index < (compact ? 7 : 5);
                        index++
                      ) ...[
                        SkeletonLine(
                          fraction: index == (compact ? 6 : 4) ? 0.65 : 1,
                          height: 12 * scale,
                        ),
                        const SizedBox(height: 10),
                      ],
                      const SizedBox(height: 12),
                      const Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SkeletonBox(width: 98, height: 26, borderRadius: 13),
                          SkeletonBox(width: 74, height: 26, borderRadius: 13),
                          SkeletonBox(width: 90, height: 26, borderRadius: 13),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const SkeletonLine(fraction: 0.22, height: 10),
                      const SizedBox(height: 30),
                      const _SectionTitle(),
                      const SizedBox(height: 16),
                      SkeletonRail(
                        itemWidth: stillHeight * 16 / 9,
                        height: stillHeight,
                        itemBuilder: (context, index) => const SkeletonBox(),
                      ),
                      const SizedBox(height: 30),
                      const _SectionTitle(),
                      const SizedBox(height: 16),
                      SkeletonRail(
                        itemWidth: cardWidth,
                        height: animeCardExtent(
                          context,
                          cardWidth,
                          dense: true,
                        ),
                        spacing: compact ? 10 : 14,
                        itemBuilder: (context, index) =>
                            const AnimeCardSkeleton(dense: true),
                      ),
                      const SizedBox(height: 30),
                      const _SectionTitle(),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: compact ? 320 : 420,
                          ),
                          child: const AspectRatio(
                            aspectRatio: 16 / 9,
                            child: SkeletonBox(borderRadius: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SkeletonLine(fraction: 0.3, height: 16),
      const SizedBox(height: 8),
      const SkeletonLine(fraction: 0.16, height: 9),
    ],
  );
}
