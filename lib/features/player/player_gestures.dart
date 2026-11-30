import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// The video surface is a sibling of the panels, so an opaque panel listener
/// blocks the entire rectangle without competing with its buttons or sliders.
class PlayerControlPanel extends StatelessWidget {
  const PlayerControlPanel({super.key, required this.child, this.onActivity});
  final Widget child;
  final VoidCallback? onActivity;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => onActivity?.call(),
    onPointerSignal: (_) => onActivity?.call(),
    child: child,
  );
}

class PlayerSurfaceGestures extends StatefulWidget {
  const PlayerSurfaceGestures({
    super.key,
    required this.mobile,
    required this.controlsVisible,
    required this.onReveal,
    required this.onTogglePlay,
    required this.onDoubleTap,
    required this.onSeekStart,
    required this.onSeekUpdate,
    required this.onSeekEnd,
    required this.onSeekCancel,
  });

  final bool mobile;
  final bool controlsVisible;
  final VoidCallback onReveal;
  final VoidCallback onTogglePlay;
  final ValueChanged<Offset> onDoubleTap;
  final GestureDragStartCallback onSeekStart;
  final void Function(DragUpdateDetails, double width) onSeekUpdate;
  final GestureDragEndCallback onSeekEnd;
  final VoidCallback onSeekCancel;

  @override
  State<PlayerSurfaceGestures> createState() => _PlayerSurfaceGesturesState();
}

class _PlayerSurfaceGesturesState extends State<PlayerSurfaceGestures> {
  bool _revealOnly = false;
  Offset _doubleTapPosition = Offset.zero;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        // Capture visibility before revealing: rebuilding on pointer down
        // must not turn this same touch into a pause on pointer up.
        _revealOnly =
            event.kind != PointerDeviceKind.mouse &&
            widget.mobile &&
            !widget.controlsVisible;
        widget.onReveal();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!_revealOnly) widget.onTogglePlay();
        },
        // Mobile taps act immediately; a second tap is play/pause, including
        // when it arrives inside Flutter's double-tap interval.
        onDoubleTapDown: widget.mobile
            ? null
            : (details) => _doubleTapPosition = details.localPosition,
        onDoubleTap: widget.mobile
            ? null
            : () => widget.onDoubleTap(_doubleTapPosition),
        onHorizontalDragStart: (details) {
          if (!_revealOnly) widget.onSeekStart(details);
        },
        onHorizontalDragUpdate: (details) {
          if (!_revealOnly) widget.onSeekUpdate(details, constraints.maxWidth);
        },
        onHorizontalDragEnd: (details) {
          if (!_revealOnly) widget.onSeekEnd(details);
        },
        onHorizontalDragCancel: () {
          if (!_revealOnly) widget.onSeekCancel();
        },
      ),
    ),
  );
}
