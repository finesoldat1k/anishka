import 'dart:async';

import 'package:anishka/ui/player/models/player_seek_feedback_data.dart';
import 'package:flutter/foundation.dart';

/// Timeline values, coalesced seeks and drag gestures for one player.
class PlayerSeekController {
  PlayerSeekController({
    required this.onSeek,
    required this.onInteraction,
    required this.onGestureStart,
    required this.canSeek,
    required this.totalDuration,
    this.coalesceDelay = const Duration(milliseconds: 450),
  });

  final Future<void> Function(Duration target) onSeek;
  final VoidCallback onInteraction;
  final VoidCallback onGestureStart;
  final bool Function() canSeek;
  final Duration Function() totalDuration;
  final Duration coalesceDelay;

  final position = ValueNotifier<Duration>(Duration.zero);
  final duration = ValueNotifier<Duration>(Duration.zero);
  final buffer = ValueNotifier<Duration>(Duration.zero);
  final dragPosition = ValueNotifier<Duration?>(null);
  final feedback = ValueNotifier<PlayerSeekFeedbackData?>(null);
  Timer? _commitTimer;
  Timer? _feedbackTimer;
  Duration? _pendingBase;
  Duration? _pendingTarget;
  Duration? _gestureStart;
  double _gestureSeconds = 0;
  bool _disposed = false;

  Duration clamp(Duration target) {
    final total = totalDuration();
    final maximum = total > Duration.zero
        ? total.inMilliseconds
        : target.inMilliseconds;
    return Duration(
      milliseconds: target.inMilliseconds.clamp(0, maximum < 0 ? 0 : maximum),
    );
  }

  Future<void> seekTo(Duration target) async {
    if (_disposed) return;
    cancelPending();
    final resolved = clamp(target);
    position.value = resolved;
    await onSeek(resolved);
  }

  Future<void> seekRelative(Duration delta) async {
    if (_disposed) return;
    final current = _pendingTarget ?? position.value;
    final target = clamp(current + delta);
    if (target == current) return;
    _queue(target);
    onInteraction();
  }

  void _queue(Duration target) {
    final base = _pendingBase ?? position.value;
    final resolved = clamp(target);
    if (resolved == (_pendingTarget ?? base)) {
      if (_pendingTarget != null) {
        _showFeedback(resolved - base, resolved);
        _scheduleCommit();
      } else {
        feedback.value = null;
      }
      return;
    }
    _pendingBase = base;
    _pendingTarget = resolved;
    _showFeedback(resolved - base, resolved);
    _scheduleCommit();
  }

  void _scheduleCommit() {
    _commitTimer?.cancel();
    _commitTimer = Timer(coalesceDelay, () {
      final target = _pendingTarget;
      final base = _pendingBase;
      _commitTimer = null;
      _pendingTarget = null;
      _pendingBase = null;
      if (target != null && target != base) unawaited(seekTo(target));
    });
  }

  void _showFeedback(Duration delta, Duration target, {bool autoHide = true}) {
    _feedbackTimer?.cancel();
    feedback.value = (delta: delta, target: target);
    if (!autoHide) return;
    _feedbackTimer = Timer(const Duration(milliseconds: 850), () {
      if (!_disposed) feedback.value = null;
    });
  }

  void startGesture() {
    if (_disposed || !canSeek()) return;
    onGestureStart();
    _feedbackTimer?.cancel();
    _commitTimer?.cancel();
    _gestureStart = _pendingTarget ?? position.value;
    _gestureSeconds = 0;
    dragPosition.value = _gestureStart;
    _showFeedback(
      _pendingBase == null ? Duration.zero : _gestureStart! - _pendingBase!,
      _gestureStart!,
      autoHide: false,
    );
    onInteraction();
  }

  void updateGesture(double delta, double width) {
    final start = _gestureStart;
    if (_disposed || start == null || width <= 0) return;
    final seconds = totalDuration().inSeconds;
    final span = seconds <= 0
        ? 180.0
        : (seconds * 0.2).clamp(120, 300).toDouble();
    _gestureSeconds += delta / width * span;
    final target = clamp(
      start + Duration(milliseconds: (_gestureSeconds * 1000).round()),
    );
    dragPosition.value = target;
    _showFeedback(target - start, target, autoHide: false);
  }

  void endGesture() {
    if (_disposed) return;
    final start = _gestureStart;
    final target = dragPosition.value;
    _gestureStart = null;
    _gestureSeconds = 0;
    dragPosition.value = null;
    if (start == null || target == null) {
      feedback.value = null;
    } else {
      _queue(target);
    }
    onInteraction();
  }

  void cancelGesture() {
    if (_disposed) return;
    _gestureStart = null;
    _gestureSeconds = 0;
    dragPosition.value = null;
    if (_pendingTarget != null) {
      _showFeedback(_pendingTarget! - _pendingBase!, _pendingTarget!);
      _scheduleCommit();
    } else {
      feedback.value = null;
    }
    onInteraction();
  }

  void cancelPending() {
    _commitTimer?.cancel();
    _pendingBase = null;
    _pendingTarget = null;
    _gestureStart = null;
    _gestureSeconds = 0;
  }

  void stop() {
    cancelPending();
    _feedbackTimer?.cancel();
  }

  void dispose() {
    _disposed = true;
    stop();
    position.dispose();
    duration.dispose();
    buffer.dispose();
    dragPosition.dispose();
    feedback.dispose();
  }
}
