import 'dart:async';

import 'package:flutter/foundation.dart';

/// Controls the transient visibility and interaction state of player overlays.
class PlayerControlsController {
  PlayerControlsController({
    required this.onChanged,
    required this.playbackAllowsHide,
    this.hideDelay = const Duration(seconds: 3),
  });

  final VoidCallback onChanged;
  final bool Function() playbackAllowsHide;
  final Duration hideDelay;

  Timer? _hideTimer;
  bool _visible = true;
  bool _menuOpen = false;
  bool _focused = false;
  bool _seekBarHovered = false;
  bool _disposed = false;

  bool get visible => _visible;
  bool get menuOpen => _menuOpen;

  bool get _canHide =>
      !_disposed &&
      playbackAllowsHide() &&
      !_menuOpen &&
      !_focused &&
      !_seekBarHovered;

  /// Shows the overlays without restarting the auto-hide delay.
  void show() {
    cancelHide();
    _setVisible(true);
  }

  /// Shows the overlays and starts the auto-hide delay when playback allows it.
  void reveal() {
    cancelHide();
    _setVisible(true);
    scheduleHide();
  }

  void openMenu() {
    cancelHide();
    final changed = !_menuOpen || !_visible;
    _menuOpen = true;
    _visible = true;
    if (changed) _notifyChanged();
  }

  void closeMenu() {
    final changed = _menuOpen;
    _menuOpen = false;
    if (changed) _notifyChanged();
    reveal();
  }

  void setFocused(bool focused) {
    _focused = focused;
    if (focused) reveal();
  }

  void setSeekBarHovered(bool hovered) {
    _seekBarHovered = hovered;
    if (hovered) {
      cancelHide();
    } else {
      scheduleHide();
    }
  }

  /// Clears the pointer state when a different episode is selected.
  void resetSeekBarHover() => _seekBarHovered = false;

  void scheduleHide() {
    cancelHide();
    if (!_canHide) return;
    _hideTimer = Timer(hideDelay, () {
      _hideTimer = null;
      if (!_canHide || !_visible) return;
      _visible = false;
      _notifyChanged();
    });
  }

  void cancelHide() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  void _setVisible(bool value) {
    if (_disposed || _visible == value) return;
    _visible = value;
    _notifyChanged();
  }

  void _notifyChanged() {
    if (!_disposed) onChanged();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    cancelHide();
  }
}
