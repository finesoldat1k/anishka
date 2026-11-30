import 'dart:async';

/// Retries indefinitely, with one request at a time and a bounded backoff.
/// A successful open is not enough: playback must actually make progress.
class PlaybackRecovery {
  PlaybackRecovery({
    required this.onRetry,
    required this.onChanged,
    this.stallTimeout = const Duration(seconds: 30),
  });

  final Future<void> Function() onRetry;
  final void Function() onChanged;
  final Duration stallTimeout;

  Timer? _retryTimer;
  Timer? _stallTimer;
  bool _running = false;
  bool _requested = false;
  bool _disposed = false;
  bool _suspended = false;
  bool _recovering = false;
  int _attempt = 0;
  int _generation = 0;

  bool get recovering => _recovering;

  /// Coalesce repeated decoder/network errors into a single retry.
  void schedule() {
    if (_disposed) return;
    _stallTimer?.cancel();
    _requested = true;
    final changed = !_recovering;
    _recovering = true;
    _scheduleTimer();
    if (changed) onChanged();
  }

  void _scheduleTimer() {
    if (_disposed ||
        _suspended ||
        _running ||
        _retryTimer != null ||
        !_requested) {
      return;
    }
    const delays = [1, 2, 4, 8, 15];
    final seconds = delays[_attempt.clamp(0, delays.length - 1)];
    _retryTimer = Timer(Duration(seconds: seconds), () {
      _retryTimer = null;
      unawaited(_run());
    });
  }

  Future<void> _run() async {
    if (_disposed || !_requested) return;
    _requested = false;
    _running = true;
    _attempt++;
    final generation = _generation;
    try {
      await onRetry();
    } catch (_) {
      if (!_disposed && generation == _generation) schedule();
    } finally {
      _running = false;
      _scheduleTimer();
    }
  }

  /// Restart the watchdog only on real progress, never on repeated errors.
  void watchForProgress({required bool expected}) {
    _stallTimer?.cancel();
    if (_disposed || _suspended || !expected || _requested) return;
    _stallTimer = Timer(stallTimeout, schedule);
  }

  void progressed() {
    if (_disposed) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    _requested = false;
    _attempt = 0;
    final changed = _recovering;
    _recovering = false;
    if (changed) onChanged();
  }

  /// New episode/quality or a deliberate stop invalidates pending callbacks.
  void reset() {
    _generation++;
    _stallTimer?.cancel();
    progressed();
  }

  void suspend() {
    _suspended = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _stallTimer?.cancel();
  }

  void resume() {
    if (_disposed) return;
    _suspended = false;
    _scheduleTimer();
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _retryTimer?.cancel();
    _stallTimer?.cancel();
  }
}

/// Protect the last useful timestamp from zeroes emitted by Player.open.
class PlaybackCheckpoint {
  Duration position = Duration.zero;
  Duration? _resumeTarget;

  void restore(Duration value) {
    position = value < Duration.zero ? Duration.zero : value;
    _resumeTarget = position > Duration.zero ? position : null;
  }

  bool update(Duration value) {
    if (value < Duration.zero) return false;
    if (value == Duration.zero && position > Duration.zero) return false;
    final target = _resumeTarget;
    if (target != null && value + const Duration(seconds: 2) < target) {
      return false;
    }
    _resumeTarget = null;
    position = value;
    return true;
  }
}
