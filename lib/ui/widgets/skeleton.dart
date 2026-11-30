import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

int skeletonItemCount(
  double available,
  double itemExtent, {
  double spacing = 0,
}) => math.max(
  1,
  ((math.max(0, available) + spacing) / (itemExtent + spacing)).ceil(),
);

/// One clock for a loading region, including nested rails and list items.
class SkeletonRegion extends StatefulWidget {
  const SkeletonRegion({super.key, required this.child});
  final Widget child;

  @override
  State<SkeletonRegion> createState() => _SkeletonRegionState();
}

class _SkeletonRegionState extends State<SkeletonRegion>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _parent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parent = context
        .dependOnInheritedWidgetOfExactType<_SkeletonClock>()
        ?.animation;
    if (_parent != null) {
      _controller?.stop();
      return;
    }
    final controller = _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      controller.stop();
      controller.value = 0.5;
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _parent != null
      ? widget.child
      : _SkeletonClock(animation: _controller!, child: widget.child);
}

class _SkeletonClock extends InheritedWidget {
  const _SkeletonClock({required this.animation, required super.child});
  final Animation<double> animation;

  @override
  bool updateShouldNotify(_SkeletonClock oldWidget) =>
      animation != oldWidget.animation;
}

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
  Widget build(BuildContext context) => SkeletonRegion(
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
        itemBuilder: (context, index) =>
            SizedBox(height: itemExtent, child: itemBuilder(context, index)),
      ),
    ),
  );
}

/// Animated placeholder used while content is loading.
///
/// The highlight sweeps across the box so the interface feels alive instead of
/// showing static grey blocks. The animation is disabled when the platform
/// asks for reduced motion.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 12,
    this.margin,
  });

  final double? width;
  final double? height;
  final double borderRadius;
  final EdgeInsetsGeometry? margin;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  static const _highlight = Color(0xFF302B28);
  AnimationController? _controller;
  late Animation<double> _animation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shared = context
        .dependOnInheritedWidgetOfExactType<_SkeletonClock>()
        ?.animation;
    if (shared != null) {
      _controller?.stop();
      _animation = shared;
      return;
    }
    final controller = _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
    _animation = controller;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      controller.stop();
      controller.value = 0.5;
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final sweep = -2.5 + 5 * _animation.value;
          return Container(
            width: widget.width,
            height: widget.height,
            margin: widget.margin,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: LinearGradient(
                colors: const [
                  AppColors.surface,
                  _highlight,
                  AppColors.surface,
                ],
                stops: const [0.2, 0.5, 0.8],
                begin: Alignment(sweep, -0.35),
                end: Alignment(sweep + 1, 0.35),
              ),
              border: Border.all(color: AppColors.border),
            ),
          );
        },
      ),
    );
  }
}

class AnimeCardSkeleton extends StatelessWidget {
  const AnimeCardSkeleton({super.key, this.dense = false});
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final titleSize = MediaQuery.textScalerOf(context)
        .scale(dense ? 11.5 : 12.5);
    final metaHeight = math.max(
      12.0,
      MediaQuery.textScalerOf(context).scale(11) * 1.55,
    );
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
            ],
          ),
        ),
        SizedBox(height: dense ? 7 : 9),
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
          height: metaHeight,
          child: const Row(
            children: [
              SkeletonBox(width: 11, height: 11, borderRadius: 6),
              SizedBox(width: 5),
              Expanded(child: SkeletonLine(fraction: 0.72, height: 9)),
            ],
          ),
        ),
      ],
    );
  }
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

class EpisodeCardSkeleton extends StatelessWidget {
  const EpisodeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(
      color: AppColors.surface.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
    child: const Row(
      children: [
        SkeletonBox(width: 26, height: 20, borderRadius: 6),
        SizedBox(width: 16),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SkeletonLine(fraction: 0.64, height: 12),
              SizedBox(height: 8),
              SkeletonLine(fraction: 0.36, height: 9),
            ],
          ),
        ),
        SizedBox(width: 12),
        SkeletonBox(width: 32, height: 32, borderRadius: 16),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SkeletonLine(
              fraction: 0.68,
              height: MediaQuery.textScalerOf(context).scale(compact ? 16 : 21),
            ),
            const SizedBox(height: 7),
            const SkeletonLine(fraction: 0.42, height: 10),
          ],
        ),
      ),
      const SizedBox(width: 16),
      const SkeletonBox(width: 48, height: 48, borderRadius: 24),
    ],
  );
}
