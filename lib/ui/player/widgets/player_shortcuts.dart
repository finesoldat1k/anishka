import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keyboard controls that defer to focused buttons, sliders and text fields.
class PlayerShortcuts extends StatelessWidget {
  const PlayerShortcuts({
    super.key,
    required this.focusNode,
    required this.onActivity,
    required this.onBack,
    required this.onDismissMenu,
    required this.onTogglePlay,
    required this.onSeekBack,
    required this.onSeekForward,
    required this.onVolumeStep,
    required this.onToggleMute,
    required this.onImmersive,
    required this.onSkip,
    required this.onNext,
    required this.onPrevious,
    required this.child,
  });

  final FocusNode focusNode;
  final VoidCallback onActivity;
  final VoidCallback onBack;
  final bool Function() onDismissMenu;
  final VoidCallback onTogglePlay;
  final VoidCallback onSeekBack;
  final VoidCallback onSeekForward;
  final ValueChanged<double> onVolumeStep;
  final VoidCallback onToggleMute;
  final VoidCallback onImmersive;
  final VoidCallback onSkip;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;
  final Widget child;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || isEditingText || hasShortcutModifier) {
      return KeyEventResult.ignored;
    }
    final repeat = event is KeyRepeatEvent;
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.tab) {
      onActivity();
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.escape) {
      if (repeat) return KeyEventResult.handled;
      if (clearKeyboardNavigationFocus()) {
        focusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (onDismissMenu()) return KeyEventResult.handled;
      onBack();
      return KeyEventResult.handled;
    }

    if (!focusNode.hasPrimaryFocus &&
        (key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowUp ||
            key == LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.keyK ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      if (repeat) return KeyEventResult.handled;
      onTogglePlay();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowLeft) {
      onSeekBack();
      onActivity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      onSeekForward();
      onActivity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      onVolumeStep(5);
      onActivity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      onVolumeStep(-5);
      onActivity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      onToggleMute();
      onActivity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      onImmersive();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyO) {
      onSkip();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN || key == LogicalKeyboardKey.keyP) {
      final action = key == LogicalKeyboardKey.keyN ? onNext : onPrevious;
      action?.call();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    autofocus: true,
    onKeyEvent: _onKeyEvent,
    child: child,
  );
}
