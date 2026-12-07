import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:material_ui/material_ui.dart';

const _wheelPlatforms = {TargetPlatform.linux, TargetPlatform.windows};

const _thumbPlatforms = {
  TargetPlatform.linux,
  TargetPlatform.windows,
  TargetPlatform.macOS,
};

bool _smoothWheelEnabled(TargetPlatform platform) =>
    !kIsWeb && _wheelPlatforms.contains(platform);

/// Forwards wheel input from page gutters with the same motion as the viewport.
void scrollFromPointer(
  ScrollPosition position,
  double delta, {
  required PointerDeviceKind kind,
}) {
  if (position is _WheelScrollPosition) {
    final context = position.context.notificationContext;
    final smooth =
        context != null &&
        _smoothWheelEnabled(
          ScrollConfiguration.of(context).getPlatform(context),
        );
    position._markPointerScroll(smooth && kind == PointerDeviceKind.mouse);
  }
  position.pointerScroll(delta);
}

/// Mouse dragging, wheel scrolling, and overflow scrollbars for the app.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
  };

  /// Desktop vertical scrollables get a visible, draggable thumb; touch
  /// platforms rely on native gestures and do not show a scrollbar. Rails stay
  /// scrollbar-free.
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final controller = details.controller;
    final horizontal =
        axisDirectionToAxis(details.direction) == Axis.horizontal;
    final platform = getPlatform(context);
    final smoothWheel =
        controller is AppWheelScrollController && _smoothWheelEnabled(platform);

    Widget result = child;
    if (controller != null && (horizontal || smoothWheel)) {
      result = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent ||
              !controller.hasClients ||
              controller.positions.length != 1) {
            return;
          }
          final position = controller.position;
          final mouse = event.kind == PointerDeviceKind.mouse;
          final wheel = smoothWheel && position is _WheelScrollPosition
              ? position
              : null;
          // The inner Scrollable registers first, but resolves after this listener.
          wheel?._markPointerScroll(mouse);
          if (!mouse ||
              !position.hasContentDimensions ||
              !position.physics.shouldAcceptUserOffset(position)) {
            return;
          }

          final double rawDelta;
          if (horizontal) {
            if (position.maxScrollExtent <= position.minScrollExtent) return;
            rawDelta = event.scrollDelta.dx != 0
                ? event.scrollDelta.dx
                : event.scrollDelta.dy;
          } else {
            if (!position.atEdge) return;
            final flipAxes = HardwareKeyboard.instance.logicalKeysPressed.any(
              pointerAxisModifiers.contains,
            );
            rawDelta = flipAxes ? event.scrollDelta.dx : event.scrollDelta.dy;
          }
          final delta = axisDirectionIsReversed(details.direction)
              ? -rawDelta
              : rawDelta;
          // Rails keep their wheel at the ends. Vertical scrollables only need a
          // fallback for an active wheel reversing at an edge Flutter won't move.
          if (delta == 0 ||
              (!horizontal && !(wheel?._stopsWheelAtEdge(delta) ?? false))) {
            return;
          }
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            position.pointerScroll(delta);
            event.respond(allowPlatformDefault: false);
          });
        },
        child: result,
      );
    }

    if (controller != null &&
        !horizontal &&
        _thumbPlatforms.contains(platform)) {
      final scrollbarScope = _RightEdgeScrollbarScopeState.maybeOf(context);
      if (scrollbarScope != null) {
        scrollbarScope.register(controller);
        return result;
      }
      result = Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        child: result,
      );
    }
    return result;
  }
}

/// Shows the active page scrollbar at the window edge without constraining the
/// page's centered content.
class RightEdgeScrollbarScope extends StatefulWidget {
  const RightEdgeScrollbarScope({super.key, required this.child});

  final Widget child;

  @override
  State<RightEdgeScrollbarScope> createState() =>
      _RightEdgeScrollbarScopeState();
}

class _RightEdgeScrollbarScopeState extends State<RightEdgeScrollbarScope> {
  ScrollPosition? _position;
  double _minExtent = 0;
  double _maxExtent = 0;
  double _pixels = 0;
  double _viewport = 0;
  double? _dragStartY;
  double _dragStartPixels = 0;
  bool _hovered = false;
  bool _capturePending = false;
  ({
    ScrollPosition? position,
    double minExtent,
    double maxExtent,
    double pixels,
    double viewport,
  })?
  _pendingCapture;

  static _RightEdgeScrollbarScopeState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_RightEdgeScrollbarScopeData>()
      ?.state;

  void register(ScrollController controller) {
    if (!controller.hasClients || controller.positions.length != 1) return;
    final position = controller.position;
    if (identical(position, _position)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !controller.hasClients ||
          controller.positions.length != 1) {
        return;
      }
      final activePosition = controller.position;
      if (!identical(activePosition, position)) return;
      // Metrics draw the thumb; its position is also needed for the first drag.
      _capture(activePosition, position: activePosition);
    });
  }

  void _capture(ScrollMetrics metrics, {required ScrollPosition? position}) {
    if (metrics.axis != Axis.vertical) return;
    _pendingCapture = (
      position: position,
      minExtent: metrics.minScrollExtent,
      maxExtent: metrics.maxScrollExtent,
      pixels: metrics.pixels,
      viewport: metrics.viewportDimension,
    );
    if (_capturePending) return;
    _capturePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _capturePending = false;
      final pending = _pendingCapture;
      _pendingCapture = null;
      if (!mounted || pending == null) return;
      if (identical(pending.position, _position) &&
          pending.minExtent == _minExtent &&
          pending.maxExtent == _maxExtent &&
          pending.pixels == _pixels &&
          pending.viewport == _viewport) {
        return;
      }
      setState(() {
        _position = pending.position ?? _position;
        _minExtent = pending.minExtent;
        _maxExtent = pending.maxExtent;
        _pixels = pending.pixels;
        _viewport = pending.viewport;
      });
    });
  }

  bool _onScrollNotification(ScrollNotification notification) {
    final notificationContext = notification.context;
    final position = notificationContext == null
        ? null
        : Scrollable.maybeOf(notificationContext)?.position;
    _capture(notification.metrics, position: position);
    return false;
  }

  void _onDragStart(DragStartDetails details) {
    _dragStartY = details.globalPosition.dy;
    _dragStartPixels = _pixels;
  }

  void _onDragUpdate(DragUpdateDetails details, double trackHeight) {
    final startY = _dragStartY;
    final position = _position;
    final range = _maxExtent - _minExtent;
    final thumbHeight = _thumbHeight(trackHeight);
    final travel = trackHeight - thumbHeight;
    if (startY == null || position == null || range <= 0 || travel <= 0) {
      return;
    }
    if (!position.hasContentDimensions) return;
    final next =
        _dragStartPixels +
        (details.globalPosition.dy - startY) * range / travel;
    position.jumpTo(next.clamp(_minExtent, _maxExtent));
  }

  double _thumbHeight(double trackHeight) {
    final range = _maxExtent - _minExtent;
    if (range <= 0 || trackHeight <= 0) return 0;
    return (_viewport / (range + _viewport) * trackHeight).clamp(
      32.0,
      trackHeight,
    );
  }

  double _thumbTop(double trackHeight, double thumbHeight) {
    final range = _maxExtent - _minExtent;
    final travel = trackHeight - thumbHeight;
    if (range <= 0 || travel <= 0) return 0;
    return ((_pixels - _minExtent) / range * travel).clamp(0.0, travel);
  }

  @override
  Widget build(BuildContext context) => _RightEdgeScrollbarScopeData(
    state: this,
    child: NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          _capture(
            notification.metrics,
            position: Scrollable.maybeOf(notification.context)?.position,
          );
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (_maxExtent > _minExtent &&
                _thumbPlatforms.contains(Theme.of(context).platform))
              Positioned(
                top: 0,
                right: 0,
                bottom: 0,
                width: 16,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final trackHeight = constraints.maxHeight;
                    final thumbHeight = _thumbHeight(trackHeight);
                    final top = _thumbTop(trackHeight, thumbHeight);
                    final color =
                        Theme.of(context).scrollbarTheme.thumbColor
                            ?.resolve(const <WidgetState>{}) ??
                        Theme.of(context).colorScheme.onSurfaceVariant;
                    return MouseRegion(
                      onEnter: (_) {
                        if (!_hovered) setState(() => _hovered = true);
                      },
                      onExit: (_) {
                        if (_hovered) setState(() => _hovered = false);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onVerticalDragStart: _onDragStart,
                        onVerticalDragUpdate: (details) =>
                            _onDragUpdate(details, trackHeight),
                        onVerticalDragEnd: (_) => _dragStartY = null,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: EdgeInsets.only(top: top, right: 3),
                            child: AnimatedContainer(
                              key: const ValueKey('page-scrollbar-thumb'),
                              duration: const Duration(milliseconds: 120),
                              width: _hovered ? 8 : 5,
                              height: thumbHeight,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _RightEdgeScrollbarScopeData extends InheritedWidget {
  const _RightEdgeScrollbarScopeData({
    required this.state,
    required super.child,
  });

  final _RightEdgeScrollbarScopeState state;

  @override
  bool updateShouldNotify(_RightEdgeScrollbarScopeData oldWidget) =>
      !identical(state, oldWidget.state);
}

/// Opts an existing scroll controller into native desktop wheel animation.
class AppWheelScrollController extends ScrollController {
  AppWheelScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
    super.onAttach,
    super.onDetach,
  });

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _WheelScrollPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    debugLabel: debugLabel,
  );
}

/// Adds native desktop wheel animation to one scrollable without a controller.
class AppWheelScroll extends StatefulWidget {
  const AppWheelScroll({
    super.key,
    required this.child,
    this.axis = Axis.vertical,
  });

  final Widget child;
  final Axis axis;

  @override
  State<AppWheelScroll> createState() => _AppWheelScrollState();
}

class _AppWheelScrollState extends State<AppWheelScroll> {
  AppWheelScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_smoothWheelEnabled(
      ScrollConfiguration.of(context).getPlatform(context),
    )) {
      return widget.child;
    }
    return PrimaryScrollController(
      controller: _controller ??= AppWheelScrollController(),
      scrollDirection: widget.axis,
      automaticallyInheritForPlatforms: _wheelPlatforms,
      child: widget.child,
    );
  }
}

class _WheelScrollPosition extends ScrollPositionWithSingleContext {
  _WheelScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    super.initialPixels,
    super.keepScrollOffset,
    super.debugLabel,
  });

  bool _mouseWheel = false;

  void _markPointerScroll(bool mouse) {
    _mouseWheel = mouse;
    // If a nested scrollable wins the signal, this position will not consume it.
    if (mouse) scheduleMicrotask(() => _mouseWheel = false);
  }

  double _clamp(double pixels) =>
      pixels.clamp(minScrollExtent, maxScrollExtent);

  static ScrollDirection _direction(double delta) =>
      delta < 0 ? ScrollDirection.forward : ScrollDirection.reverse;

  bool _stopsWheelAtEdge(double delta) {
    final current = activity;
    return current is _WheelScrollActivity &&
        current.direction != _direction(delta) &&
        _clamp(pixels + delta) == pixels;
  }

  @override
  void pointerScroll(double delta) {
    final mouse = _mouseWheel;
    _mouseWheel = false;
    if (!mouse || delta == 0) {
      super.pointerScroll(delta);
      return;
    }

    final current = activity;
    final direction = _direction(delta);
    final base =
        current is _WheelScrollActivity && current.direction == direction
        ? current.target
        : pixels;
    final target = _clamp(base + delta * 3);
    if (target == pixels) {
      if (current is _WheelScrollActivity) goIdle();
      return;
    }

    updateUserScrollDirection(direction);
    beginActivity(
      _WheelScrollActivity(
        this,
        from: pixels,
        target: target,
        direction: direction,
        vsync: context.vsync,
      ),
    );
  }
}

class _WheelScrollActivity extends DrivenScrollActivity {
  _WheelScrollActivity(
    super.delegate, {
    required super.from,
    required this.target,
    required this.direction,
    required super.vsync,
  }) : super(
         to: target,
         duration: const Duration(milliseconds: 220),
         curve: Curves.easeOutCubic,
       );

  final double target;
  final ScrollDirection direction;

  @override
  bool get shouldIgnorePointer => false;

  // A drag that interrupts a wheel animation should not inherit its momentum.
  @override
  double get velocity => 0.0;

  @override
  bool applyMoveTo(double value) {
    // Flutter can transfer this activity to a different scroll position.
    if (delegate case final ScrollPosition position
        when position.hasContentDimensions) {
      final min = position.minScrollExtent;
      final max = position.maxScrollExtent;
      final boundedValue = value.clamp(min, max);
      final boundedTarget = target.clamp(min, max);
      // Stop at the new edge if the original destination is outside it.
      return super.applyMoveTo(boundedValue) &&
          (target == boundedTarget || boundedValue != boundedTarget);
    }
    return super.applyMoveTo(value);
  }
}
