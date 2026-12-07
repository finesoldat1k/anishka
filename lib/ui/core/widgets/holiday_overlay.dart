import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anishka/ui/core/widgets/holiday_snow_painter.dart';
import 'package:flutter/widgets.dart';

/// Ordinary pages opt into the decorations; players and modal routes do not.
class HolidayDecorations extends StatefulWidget {
  const HolidayDecorations({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  static bool enabledOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HolidayScope>()?.enabled ??
      false;

  @override
  State<HolidayDecorations> createState() => _HolidayDecorationsState();
}

class _HolidayDecorationsState extends State<HolidayDecorations>
    with SingleTickerProviderStateMixin {
  late final _timeline = _HolidayTimeline(vsync: this)
    ..addListener(_scheduleLayerUpdate);
  late final _snow = HolidaySnowPainter(
    _timeline.clock,
    visibility: _timeline,
    isVisible: () => _timeline.hasActiveScene,
  );
  late final _garland = _GarlandPainter(
    _timeline.clock,
    visibility: _timeline,
    isVisible: () => _timeline.hasVisibleScene,
  );
  bool _layerUpdateScheduled = false;

  void _scheduleLayerUpdate() {
    if (_layerUpdateScheduled) return;
    _layerUpdateScheduled = true;
    // Pages register while the navigator is building. Coalesce route changes
    // after layout so the shared layer stays mounted throughout a transition.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _layerUpdateScheduled = false;
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return _HolidayScope(
      enabled: widget.enabled,
      timeline: _timeline,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_timeline.hasVisibleScene)
            Positioned(
              top: media.padding.top,
              bottom: media.padding.bottom + media.viewInsets.bottom,
              left: media.padding.left,
              right: media.padding.right,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_timeline.hasActiveScene)
                          RepaintBoundary(
                            child: CustomPaint(
                              key: const ValueKey('holiday-snow'),
                              painter: _snow,
                              willChange: true,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: _railHeight(
                            Size(media.size.width, constraints.maxHeight),
                          ),
                          child: ClipRect(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                key: const ValueKey('holiday-garland'),
                                painter: _garland,
                                willChange: _timeline.hasActiveScene,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HolidayScope extends InheritedWidget {
  const _HolidayScope({
    required this.enabled,
    required this.timeline,
    required super.child,
  });

  final bool enabled;
  final _HolidayTimeline timeline;

  @override
  bool updateShouldNotify(_HolidayScope oldWidget) =>
      enabled != oldWidget.enabled || timeline != oldWidget.timeline;
}

/// One retained clock drives all ordinary routes; only visible scenes request
/// frames. Modal routes and playback pause it without losing its current phase.
class _HolidayTimeline extends ChangeNotifier {
  _HolidayTimeline({required TickerProvider vsync})
    : clock = AnimationController(
        vsync: vsync,
        duration: const Duration(seconds: 120),
      ) {
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        _syncAnimation();
      },
    );
  }

  final AnimationController clock;
  final _activeScenes = <Object>{};
  final _visibleScenes = <Object>{};
  late final AppLifecycleListener _lifecycle;
  late bool _foreground;
  bool get hasActiveScene => _activeScenes.isNotEmpty;
  bool get hasVisibleScene => _visibleScenes.isNotEmpty;

  void update(Object scene, {required bool active}) {
    final wasActive = hasActiveScene;
    final wasVisible = hasVisibleScene;
    _visibleScenes.add(scene);
    if (active) {
      _activeScenes.add(scene);
    } else {
      _activeScenes.remove(scene);
    }
    _syncAnimation();
    if (wasActive != hasActiveScene || wasVisible != hasVisibleScene) {
      notifyListeners();
    }
  }

  void detach(Object scene) {
    final wasActive = hasActiveScene;
    final wasVisible = hasVisibleScene;
    _activeScenes.remove(scene);
    _visibleScenes.remove(scene);
    _syncAnimation();
    if (wasActive != hasActiveScene || wasVisible != hasVisibleScene) {
      notifyListeners();
    }
  }

  void _syncAnimation() {
    if (_foreground && _activeScenes.isNotEmpty) {
      if (!clock.isAnimating) clock.repeat();
    } else {
      clock.stop(canceled: false);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    clock.dispose();
    super.dispose();
  }
}

double _railHeight(Size available) => available.height < 400
    ? 16
    : available.width < 600
    ? 24
    : 28;

/// Reserves the garland rail and marks ordinary routes as decorated. Standalone
/// overlays paint locally; app routes share a retained layer above the navigator.
class HolidayOverlay extends StatelessWidget {
  const HolidayOverlay({
    super.key,
    this.enabled,
    this.extendBodyBehindGarland = false,
    required this.child,
  });

  final bool? enabled;

  /// Lets page artwork fill the rail while controls keep its safe-area inset.
  final bool extendBodyBehindGarland;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_HolidayScope>();
    final active = enabled ?? scope?.enabled ?? false;
    final media = MediaQuery.of(context);
    final current = ModalRoute.isCurrentOf(context) ?? true;
    return LayoutBuilder(
      builder: (context, constraints) {
        final usableHeight = constraints.maxHeight - media.padding.vertical;
        final railHeight = active
            ? _railHeight(Size(constraints.maxWidth, usableHeight))
            : 0.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: extendBodyBehindGarland ? 0 : railHeight,
              ),
              child: extendBodyBehindGarland
                  ? MediaQuery(
                      data: media.copyWith(
                        padding: media.padding.copyWith(
                          top: media.padding.top + railHeight,
                        ),
                      ),
                      child: child,
                    )
                  : child,
            ),
            if (active && current)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: _HolidayScene(
                      key: ObjectKey(scope?.timeline),
                      timeline: scope?.timeline,
                      railHeight: railHeight,
                      padding: media.padding,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A still miniature of the page decorations, without a timeline or ticker.
class HolidayDecorationPreview extends StatelessWidget {
  const HolidayDecorationPreview({super.key, required this.child});

  final Widget child;
  static const _stillFrame = AlwaysStoppedAnimation<double>(.18);

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(11),
    child: Stack(
      children: [
        Padding(padding: const EdgeInsets.only(top: 12), child: child),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('holiday-preview-snow'),
                  painter: _HolidayPreviewSnowPainter(),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 12,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('holiday-preview-garland'),
                  painter: _GarlandPainter(_stillFrame),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _HolidayPreviewSnowPainter extends CustomPainter {
  final _snow = HolidaySnowPainter(HolidayDecorationPreview._stillFrame);
  static const _scale = .4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(_scale);
    _snow.paint(canvas, Size(size.width / _scale, size.height / _scale));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HolidayPreviewSnowPainter oldDelegate) => false;
}

class _HolidayScene extends StatefulWidget {
  const _HolidayScene({
    super.key,
    required this.railHeight,
    required this.padding,
    this.timeline,
  });

  final double railHeight;
  final EdgeInsets padding;
  final _HolidayTimeline? timeline;

  @override
  State<_HolidayScene> createState() => _HolidaySceneState();
}

class _HolidaySceneState extends State<_HolidayScene>
    with SingleTickerProviderStateMixin {
  late final _timeline = widget.timeline ?? _HolidayTimeline(vsync: this);
  late final _snow = HolidaySnowPainter(_timeline.clock);
  late final _garland = _GarlandPainter(_timeline.clock);
  bool _motionAllowed = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionAllowed =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context) &&
        !MediaQuery.highContrastOf(context);
    _timeline.update(this, active: _motionAllowed);
  }

  @override
  void dispose() {
    _timeline.detach(this);
    if (widget.timeline == null) _timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.timeline != null
      ? const SizedBox.expand()
      : Stack(
          fit: StackFit.expand,
          children: [
            if (widget.timeline == null &&
                !MediaQuery.disableAnimationsOf(context) &&
                !MediaQuery.accessibleNavigationOf(context) &&
                !MediaQuery.highContrastOf(context))
              Positioned(
                top: widget.padding.top,
                bottom: widget.padding.bottom,
                left: widget.padding.left,
                right: widget.padding.right,
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('holiday-snow'),
                    painter: _snow,
                    willChange: true,
                  ),
                ),
              ),
            Positioned(
              top: widget.padding.top,
              left: widget.padding.left,
              right: widget.padding.right,
              height: widget.railHeight,
              child: ClipRect(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('holiday-garland'),
                    painter: _garland,
                    willChange: _motionAllowed,
                  ),
                ),
              ),
            ),
          ],
        );
}

class _GarlandPainter extends CustomPainter {
  _GarlandPainter(this.clock, {Listenable? visibility, this.isVisible})
    : super(
        repaint: visibility == null
            ? clock
            : Listenable.merge([clock, visibility]),
      );

  final Animation<double> clock;
  final bool Function()? isVisible;
  static final _styles = [
    for (final color in const [
      Color(0xFFFFCD7C),
      Color(0xFFEF8997),
      Color(0xFF75D6AE),
      Color(0xFF8DCBEE),
      Color(0xFFC6A5EE),
    ])
      _BulbStyle(color),
  ];
  static final _bulb = Path()
    ..moveTo(-2.1, 2.5)
    ..cubicTo(-3.3, 4, -4.0, 6.8, -3.5, 9)
    ..cubicTo(-3.1, 12, -1.4, 14.5, 0, 15)
    ..cubicTo(1.4, 14.5, 3.1, 12, 3.5, 9)
    ..cubicTo(4.0, 6.8, 3.3, 4, 2.1, 2.5)
    ..close();
  static const _cap = Rect.fromLTWH(-2.3, 0, 4.6, 3.2);
  static const _halo = Offset(0, 8);
  static const _glint = Rect.fromLTWH(-1.8, 4.2, 1.3, 4.2);
  final _wireShadow = Paint()
    ..color = const Color(0x7004070A)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2;
  final _wirePaint = Paint()
    ..color = const Color(0xC2547868)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  final _wireHighlight = Paint()
    ..color = const Color(0x807D9B7E)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.45;
  final _socketPaint = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(-2.3, 0),
      const Offset(2.3, 0),
      const [Color(0xFF65664D), Color(0xFFD7C392), Color(0xFF777456)],
      const [0, 0.45, 1],
    );
  final _glintPaint = Paint()..color = const Color(0xADFFFFFF);
  final _needlePaint = Paint()
    ..color = const Color(0x9C477664)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 0.9;
  final _bulbs = Float32List(72 * 3);
  Path _wire = Path();
  Path _needles = Path();
  double _width = 0;
  int _count = 0;

  void _layout(double width) {
    if (_width == width) return;
    _width = width;
    final segments = math.max(1, (width / 240).round());
    final span = width / segments;
    double wireY(double x) {
      final t = (x % span) / span;
      return 1.8 + 20 * t * (1 - t);
    }

    _wire = Path()..moveTo(0, 1.8);
    for (var segment = 0; segment < segments; segment++) {
      _wire.quadraticBezierTo(
        (segment + 0.5) * span,
        11.8,
        (segment + 1) * span,
        1.8,
      );
    }
    _needles = Path();
    for (var x = 12.0; x < width; x += 20) {
      final y = wireY(x);
      _needles
        ..moveTo(x - 4, y + 2.8)
        ..lineTo(x, y)
        ..lineTo(x - 3.4, y - 2.0);
    }
    _count = (width / 48).round().clamp(3, 72);
    final spacing = width / _count;
    for (var index = 0; index < _count; index++) {
      final offset = index * 3;
      final x = (index + 0.5) * spacing;
      _bulbs[offset] = x;
      _bulbs[offset + 1] = wireY(x);
      _bulbs[offset + 2] = 1.8 + (index % 3) * 0.65;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || isVisible?.call() == false) return;
    final scale = size.height / 28;
    _layout(size.width / scale);
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(_wire, _wireShadow);
    canvas.drawPath(_needles, _needlePaint);
    canvas.drawPath(_wire, _wirePaint);
    canvas.drawPath(_wire, _wireHighlight);
    final angle = clock.value * math.pi * 2;
    for (var index = 0; index < _count; index++) {
      final offset = index * 3;
      final drop = _bulbs[offset + 2];
      final style = _styles[index % _styles.length];
      final pulse = 0.5 + 0.5 * math.sin(angle * 20 - index * 0.7);
      final glow = (pulse * 15).round();
      canvas.save();
      canvas.translate(_bulbs[offset], _bulbs[offset + 1]);
      canvas.rotate(math.sin(angle * 10 + index * 0.8) * 0.055);
      canvas.drawLine(Offset.zero, Offset(0, drop + 1), _wirePaint);
      canvas.translate(0, drop);
      canvas.drawCircle(_halo, 13, style.halos[glow]);
      canvas.drawRRect(
        RRect.fromRectAndRadius(_cap, const Radius.circular(0.8)),
        _socketPaint,
      );
      canvas.drawPath(_bulb, style.glass);
      canvas.drawOval(const Rect.fromLTWH(-2.4, 3, 4.8, 9), style.cores[glow]);
      canvas.drawOval(_glint, _glintPaint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GarlandPainter oldDelegate) =>
      oldDelegate.clock != clock || oldDelegate.isVisible != isVisible;
}

class _BulbStyle {
  _BulbStyle(Color color) {
    glass = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(-1.1, 6),
        9,
        [
          Color.lerp(color, const Color(0xFFFFFFFF), 0.62)!,
          color,
          Color.lerp(color, const Color(0xFF1E252B), 0.38)!,
        ],
        const [0, 0.5, 1],
      );
    final halo = ui.Gradient.radial(
      const Offset(0, 8),
      13,
      [
        color.withValues(alpha: 0.42),
        color.withValues(alpha: 0.13),
        color.withValues(alpha: 0),
      ],
      const [0, 0.38, 1],
    );
    final core = ui.Gradient.radial(const Offset(-0.4, 6.5), 6, [
      const Color(0xF2FFF7E6),
      Color.lerp(color, const Color(0xFFFFFFFF), 0.5)!.withValues(alpha: 0),
    ]);
    for (var level = 0; level < 16; level++) {
      final brightness = 0.45 + level / 15 * 0.55;
      final tint = const Color(0xFFFFFFFF).withValues(alpha: brightness);
      halos.add(
        Paint()
          ..shader = halo
          ..color = tint,
      );
      cores.add(
        Paint()
          ..shader = core
          ..color = tint,
      );
    }
  }

  late final Paint glass;
  final halos = <Paint>[];
  final cores = <Paint>[];
}
