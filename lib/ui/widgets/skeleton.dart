import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import 'anime_layout.dart';

int skeletonItemCount(
  double available,
  double itemExtent, {
  double spacing = 0,
}) => math.max(
  1,
  ((math.max(0, available) + spacing) / (itemExtent + spacing)).ceil(),
);

/// One highlight painted over all placeholders in viewport coordinates.
/// Nested regions, including slivers and rails, reuse the outer surface.
class SkeletonRegion extends StatefulWidget {
  const SkeletonRegion({super.key, required this.child}) : _sliver = false;
  const SkeletonRegion.sliver({super.key, required this.child})
    : _sliver = true;

  final Widget child;
  final bool _sliver;

  @override
  State<SkeletonRegion> createState() => _SkeletonRegionState();
}

class _SkeletonRegionState extends State<SkeletonRegion>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  _SkeletonRegionState? _parent;
  final _boxes = <_RenderSkeletonBox>{};
  _SkeletonSurfacePainter? _surface;
  bool _disableAnimations = false;
  bool _animationScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parent = context
        .dependOnInheritedWidgetOfExactType<_SkeletonScope>()
        ?.region;
    if (_parent != null) {
      _controller?.stop();
      return;
    }
    _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    );
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncAnimation();
  }

  void _register(_RenderSkeletonBox box) {
    _boxes.add(box);
    _scheduleAnimation();
  }

  void _unregister(_RenderSkeletonBox box) {
    _boxes.remove(box);
    _scheduleAnimation();
  }

  void _scheduleAnimation() {
    if (_animationScheduled) return;
    _animationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _animationScheduled = false;
      if (!mounted) return;
      _syncAnimation();
      _surface?.markNeedsPaint();
    });
  }

  void _syncAnimation() {
    final controller = _controller;
    if (controller == null) return;
    if (_parent != null || _disableAnimations || _boxes.isEmpty) {
      controller.stop();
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
      : _SkeletonScope(
          region: this,
          child: _SkeletonSurface(
            region: this,
            sliver: widget._sliver,
            child: widget._sliver
                ? widget.child
                : RepaintBoundary(child: widget.child),
          ),
        );
}

class _SkeletonScope extends InheritedWidget {
  const _SkeletonScope({required this.region, required super.child});
  final _SkeletonRegionState region;

  @override
  bool updateShouldNotify(_SkeletonScope oldWidget) =>
      region != oldWidget.region;
}

class _SkeletonSurface extends SingleChildRenderObjectWidget {
  const _SkeletonSurface({
    required this.region,
    required this.sliver,
    required super.child,
  });

  final _SkeletonRegionState region;
  final bool sliver;

  @override
  RenderObject createRenderObject(BuildContext context) => sliver
      ? _RenderSliverSkeletonSurface(region)
      : _RenderSkeletonSurface(region);
}

mixin _SkeletonSurfacePainter on RenderObject {
  late final _SkeletonRegionState region;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    region._surface = this;
    region._controller!.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    region._controller!.removeListener(markNeedsPaint);
    region._surface = null;
    super.detach();
  }

  void paintHighlight(PaintingContext context, Offset offset) {
    if (region._disableAnimations || region._boxes.isEmpty) return;
    final bounds = paintBounds;
    if (bounds.isEmpty) return;

    // Union the placeholder silhouettes before painting: overlapping poster
    // badges receive the same highlight, without an extra bright rectangle.
    final mask = Path();
    for (final box in region._boxes) {
      final path = box.highlightPath(this, bounds);
      if (path != null) mask.addPath(path, Offset.zero);
    }
    if (mask.getBounds().isEmpty) return;

    final sweep = -2.4 + 4.8 * region._controller!.value;
    final shader = LinearGradient(
      begin: Alignment(sweep - 0.7, -0.45),
      end: Alignment(sweep + 0.7, 0.45),
      colors: const [
        Color(0x00FFFFFF),
        Color(0x0CFFFFFF),
        Color(0x26FFFFFF),
        Color(0x0CFFFFFF),
        Color(0x00FFFFFF),
      ],
      stops: const [0, 0.3, 0.5, 0.7, 1],
    ).createShader(bounds);

    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..clipRect(bounds)
      ..drawPath(mask, Paint()..shader = shader)
      ..restore();
  }
}

class _RenderSkeletonSurface extends RenderProxyBox
    with _SkeletonSurfacePainter {
  _RenderSkeletonSurface(_SkeletonRegionState region) {
    this.region = region;
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    paintHighlight(context, offset);
  }
}

class _RenderSliverSkeletonSurface extends RenderProxySliver
    with _SkeletonSurfacePainter {
  _RenderSliverSkeletonSurface(_SkeletonRegionState region) {
    this.region = region;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    paintHighlight(context, offset);
  }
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

/// Static placeholder shape; the surrounding region paints its highlight.
class SkeletonBox extends StatelessWidget {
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
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<_SkeletonScope>() == null) {
      return SkeletonRegion(child: Builder(builder: _buildShape));
    }
    return _buildShape(context);
  }

  Widget _buildShape(BuildContext context) {
    final region = context
        .dependOnInheritedWidgetOfExactType<_SkeletonScope>()!
        .region;
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        margin: margin,
        child: _SkeletonShape(region: region, borderRadius: borderRadius),
      ),
    );
  }
}

class _SkeletonShape extends LeafRenderObjectWidget {
  const _SkeletonShape({required this.region, required this.borderRadius});
  final _SkeletonRegionState region;
  final double borderRadius;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSkeletonBox(region, borderRadius);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSkeletonBox renderObject,
  ) {
    renderObject.update(region, borderRadius);
  }
}

class _RenderSkeletonBox extends RenderBox {
  _RenderSkeletonBox(this._region, this._borderRadius);
  _SkeletonRegionState _region;
  double _borderRadius;

  void update(_SkeletonRegionState region, double borderRadius) {
    if (_region != region) {
      if (attached) _region._unregister(this);
      _region = region;
      if (attached) _region._register(this);
    }
    if (_borderRadius != borderRadius) {
      _borderRadius = borderRadius;
      markNeedsPaint();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _region._register(this);
  }

  @override
  void detach() {
    _region._unregister(this);
    super.detach();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.smallest;

  @override
  void performLayout() => size = computeDryLayout(constraints);

  RRect get _shape =>
      BorderRadius.circular(_borderRadius).toRRect(Offset.zero & size);

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = _shape.shift(offset);
    context.canvas.drawRRect(rect, Paint()..color = AppColors.surface);
    Border.all(color: AppColors.border).paint(
      context.canvas,
      offset & size,
      borderRadius: BorderRadius.circular(_borderRadius),
    );
  }

  Path? highlightPath(RenderObject surface, Rect bounds) {
    if (!attached || !hasSize || size.isEmpty) return null;
    final clips = <Path>[];
    RenderObject current = this;
    while (current != surface) {
      final ancestor = current.parent;
      if (ancestor == null || !ancestor.paintsChild(current)) return null;
      final clip = _paintClip(ancestor, current);
      if (clip != null) {
        clips.add(clip.transform(ancestor.getTransformTo(surface).storage));
      }
      current = ancestor;
    }

    var path = (Path()..addRRect(_shape)).transform(
      getTransformTo(surface).storage,
    );
    if (!path.getBounds().overlaps(bounds)) return null;
    for (final clip in clips) {
      path = Path.combine(PathOperation.intersect, path, clip);
    }
    return path;
  }
}

Path? _paintClip(RenderObject ancestor, RenderObject child) {
  if (ancestor is RenderClipRect && ancestor.clipBehavior != Clip.none) {
    return Path()..addRect(
      ancestor.clipper?.getClip(ancestor.size) ?? Offset.zero & ancestor.size,
    );
  }
  if (ancestor is RenderClipRRect && ancestor.clipBehavior != Clip.none) {
    final rect =
        ancestor.clipper?.getClip(ancestor.size) ??
        ancestor.borderRadius
            .resolve(ancestor.textDirection)
            .toRRect(Offset.zero & ancestor.size);
    return Path()..addRRect(rect);
  }
  if (ancestor is RenderClipOval && ancestor.clipBehavior != Clip.none) {
    return Path()..addOval(
      ancestor.clipper?.getClip(ancestor.size) ?? Offset.zero & ancestor.size,
    );
  }
  if (ancestor is RenderClipPath && ancestor.clipBehavior != Clip.none) {
    return ancestor.clipper?.getClip(ancestor.size) ??
        (Path()..addRect(Offset.zero & ancestor.size));
  }
  final rect = ancestor.describeApproximatePaintClip(child);
  return rect == null ? null : (Path()..addRect(rect));
}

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

/// Language tags and source metadata take up real space in a voice row.
class VoiceTileSkeleton extends StatelessWidget {
  const VoiceTileSkeleton({super.key, required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 13 : 16,
        vertical: compact ? 12 : 14,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.74),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          SkeletonBox(
            width: compact ? 46 : 52,
            height: compact ? 46 : 52,
            borderRadius: 14,
          ),
          SizedBox(width: compact ? 13 : 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonLine(
                  fraction: 0.65,
                  height: scaler.scale(compact ? 13.5 : 15),
                ),
                const SizedBox(height: 7),
                SkeletonLine(fraction: 0.46, height: scaler.scale(9)),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    SkeletonBox(
                      width: 72,
                      height: scaler.scale(10) + 8,
                      borderRadius: 8,
                    ),
                    SkeletonBox(
                      width: 58,
                      height: scaler.scale(10) + 8,
                      borderRadius: 8,
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                SkeletonLine(fraction: 0.78, height: scaler.scale(9)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const SkeletonBox(width: 20, height: 20, borderRadius: 10),
        ],
      ),
    );
  }
}

class TranslationFiltersSkeleton extends StatelessWidget {
  const TranslationFiltersSkeleton({super.key});

  @override
  Widget build(BuildContext context) => SkeletonRegion(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              SkeletonBox(width: 40, height: 40),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SkeletonLine(fraction: 0.55, height: 12),
                    SizedBox(height: 7),
                    SkeletonLine(fraction: 0.4, height: 10),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget group() => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SkeletonLine(fraction: 0.3, height: 10),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      SkeletonBox(width: 52, height: 40),
                      SkeletonBox(width: 78, height: 40),
                      SkeletonBox(width: 84, height: 40),
                    ],
                  ),
                ],
              );
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              if (constraints.maxWidth >= 740 * scale) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: group()),
                    const SizedBox(width: 24),
                    Expanded(child: group()),
                  ],
                );
              }
              return Column(
                children: [group(), const SizedBox(height: 16), group()],
              );
            },
          ),
        ],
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
