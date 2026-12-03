import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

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
