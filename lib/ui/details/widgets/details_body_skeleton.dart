import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_skeleton.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

class DetailsBodySkeleton extends StatelessWidget {
  const DetailsBodySkeleton({
    super.key,
    required this.compact,
    required this.padding,
  });

  final bool compact;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardWidth = compact ? 138.0 : 156.0;
    final stillHeight = compact ? 118.0 : 172.0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: pageInsets(
            context,
            horizontal: padding,
            top: 28,
            bottom: 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < (compact ? 7 : 5); index++) ...[
                SkeletonLine(
                  fraction: index == (compact ? 6 : 4) ? 0.65 : 1,
                  height: 12 * scale,
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: SkeletonBox(width: 100, height: 40, borderRadius: 8),
              ),
              const SizedBox(height: 18),
              SkeletonLine(fraction: 0.74, height: 12 * scale),
              const SizedBox(height: 14),
              SkeletonLine(fraction: 0.42, height: 12 * scale),
              const SizedBox(height: 30),
              const _SectionTitle(),
              const SizedBox(height: 16),
              SkeletonRail(
                itemWidth: stillHeight * 16 / 9,
                height: stillHeight,
                itemBuilder: (context, index) => const SkeletonBox(),
              ),
              const SizedBox(height: 30),
              const Row(
                children: [
                  Expanded(child: _SectionTitle()),
                  SizedBox(width: 16),
                  SkeletonBox(width: 100, height: 42, borderRadius: 8),
                ],
              ),
              const SizedBox(height: 16),
              SkeletonRail(
                itemWidth: cardWidth,
                height: animeCardExtent(context, cardWidth, dense: true),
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
                  constraints: BoxConstraints(maxWidth: compact ? 320 : 420),
                  child: const AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        SkeletonBox(borderRadius: 14),
                        Center(
                          child: SkeletonBox(
                            width: 56,
                            height: 56,
                            borderRadius: 28,
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 14,
                          child: SkeletonLine(fraction: 0.7, height: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 36),
              const SkeletonLine(fraction: 0.56, height: 10),
            ],
          ),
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
