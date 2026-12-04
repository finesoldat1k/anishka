import 'dart:async';

import 'package:anishka/data/services/playback/frame_extractor.dart';
import 'package:flutter/foundation.dart';

/// Debounces hover requests, serializes decoder work and retains a bounded LRU.
class FramePreviewController extends ChangeNotifier {
  FramePreviewController(
    this.extractor, {
    this.delay = const Duration(milliseconds: 180),
    this.capacity = 40,
  });

  final FrameExtractor extractor;
  final Duration delay;
  final int capacity;
  final Map<int, Uint8List> _cache = {};
  Timer? _timer;
  int _generation = 0;
  int? _wanted;
  bool _running = false;
  bool _disposed = false;
  bool loading = false;
  Uint8List? bytes;

  void show(Duration position) {
    if (_disposed) return;
    final second = position.inSeconds.clamp(0, 1 << 31);
    if (_wanted == second) return;
    _wanted = second;
    _generation++;
    _timer?.cancel();
    final cached = _cache.remove(second);
    if (cached == null) {
      bytes = null;
    } else {
      _cache[second] = cached;
      bytes = Uint8List.fromList(cached);
    }
    loading = bytes == null && extractor.supported;
    notifyListeners();
    if (loading) _timer = Timer(delay, _load);
  }

  Future<void> _load() async {
    if (_running || _disposed || _wanted == null || !loading) return;
    _running = true;
    final second = _wanted!;
    final generation = _generation;
    Uint8List? result;
    try {
      final decoded = await extractor.extract(Duration(seconds: second));
      result = decoded == null || decoded.isEmpty
          ? null
          : Uint8List.fromList(decoded);
    } catch (_) {
      // A failed thumbnail must never interrupt playback or surface an error.
    }
    _running = false;
    if (_disposed) return;
    if (result != null) {
      _cache[second] = Uint8List.fromList(result);
      while (_cache.length > capacity && _cache.isNotEmpty) {
        _cache.remove(_cache.keys.first);
      }
    }
    // A newer hover can return to the timestamp already being decoded.
    if (generation == _generation || (_wanted == second && result != null)) {
      bytes = result;
      loading = false;
      notifyListeners();
    } else if (_wanted != null && loading && !(_timer?.isActive ?? false)) {
      unawaited(_load());
    }
  }

  void hide() {
    if (_disposed) return;
    _timer?.cancel();
    _generation++;
    _wanted = null;
    bytes = null;
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _cache.clear();
    unawaited(extractor.dispose());
    super.dispose();
  }
}
