import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Mouse dragging and wheel scrolling for horizontal rails, without scrollbars.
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

  /// The app never shows scrollbars: rails and pages stay visually clean.
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final controller = details.controller;
    if (axisDirectionToAxis(details.direction) != Axis.horizontal ||
        controller == null) {
      return child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent ||
            event.kind != PointerDeviceKind.mouse ||
            !controller.hasClients ||
            controller.positions.length != 1) {
          return;
        }
        final position = controller.position;
        if (!position.hasContentDimensions ||
            position.maxScrollExtent <= position.minScrollExtent ||
            !position.physics.shouldAcceptUserOffset(position)) {
          return;
        }
        final delta = event.scrollDelta.dx != 0
            ? event.scrollDelta.dx
            : event.scrollDelta.dy;
        if (delta == 0) return;
        // Register before the surrounding page gets the signal. Keep claiming
        // it at the rail's ends so the page does not jump under the pointer.
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          position.pointerScroll(
            axisDirectionIsReversed(details.direction) ? -delta : delta,
          );
          event.respond(allowPlatformDefault: false);
        });
      },
      child: child,
    );
  }
}
