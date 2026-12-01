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

// Thumb width (8 px) plus cross-axis margin (2 px) on desktop/Web.
const _thumbGutter = 10.0;

bool _smoothWheelEnabled(TargetPlatform platform) =>
    !kIsWeb && _wheelPlatforms.contains(platform);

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

  /// Vertical scrollables get a scrollbar that only paints its thumb when the
  /// content overflows. Desktop and Web keep a visible, draggable thumb; touch
  /// platforms show it while scrolling. Rails stay scrollbar-free.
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

    if (controller != null && !horizontal) {
      final persistent = kIsWeb || _thumbPlatforms.contains(platform);
      Widget content = result;
      if (persistent) {
        // Reserve the thumb track (8 px thumb + 2 px margin) so the thumb
        // never covers list content.
        content = Padding(
          padding: const EdgeInsets.only(right: _thumbGutter),
          child: result,
        );
      }
      result = Scrollbar(
        controller: controller,
        thumbVisibility: persistent ? true : null,
        interactive: persistent ? true : null,
        child: content,
      );
    }
    return result;
  }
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
    final target = _clamp(base + delta);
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
         duration: const Duration(milliseconds: 120),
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
