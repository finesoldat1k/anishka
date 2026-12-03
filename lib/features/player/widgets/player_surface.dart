import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Gestures on the video surface remain independent from the control panels;
/// an opaque panel listener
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
    required this.onSurfaceTap,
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
  final bool Function() onSurfaceTap;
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
  bool _surfaceTapConsumed = false;
  Offset _doubleTapPosition = Offset.zero;

  void _togglePlay() {
    if (!_revealOnly && !_surfaceTapConsumed) widget.onTogglePlay();
  }

  Widget _tapZone({required String name, double? seekOffset}) {
    return GestureDetector(
      key: ValueKey('player-$name-zone'),
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlay,
      // Keep mobile taps immediate, including the touch that follows a reveal.
      // On desktop, a center double click toggles playback once and never seeks.
      onDoubleTapDown: widget.mobile || seekOffset == null
          ? null
          : (details) => _doubleTapPosition =
                details.localPosition + Offset(seekOffset, 0),
      onDoubleTap: widget.mobile
          ? null
          : seekOffset == null
          ? _togglePlay
          : () => widget.onDoubleTap(_doubleTapPosition),
      child: const SizedBox.expand(),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        _surfaceTapConsumed = widget.onSurfaceTap();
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
        child: Row(
          children: [
            Expanded(
              flex: 35,
              child: _tapZone(name: 'seek-left', seekOffset: 0),
            ),
            Expanded(flex: 30, child: _tapZone(name: 'center')),
            Expanded(
              flex: 35,
              child: _tapZone(
                name: 'seek-right',
                seekOffset: constraints.maxWidth * 0.65,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
