import 'dart:async';
import 'dart:typed_data';

import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/playback/frame_extractor.dart';
import 'package:media_kit/media_kit.dart';

FrameExtractor createExtractor(ResolvedStream stream) =>
    NativeFrameExtractor(stream);

/// A silent, small, independent decoder. Never seeks or pauses the real player.
class NativeFrameExtractor implements FrameExtractor {
  NativeFrameExtractor(this.stream, {this.onError});

  final ResolvedStream stream;
  final void Function(Object error)? onError;
  Player? _player;
  StreamSubscription<String>? _errors;
  String? _decodeError;
  bool _opened = false;
  bool _disposed = false;

  @override
  bool get supported => true;

  Future<Player> _ensurePlayer() async {
    final existing = _player;
    if (existing != null) return existing;
    final player = Player(
      configuration: const PlayerConfiguration(
        vo: 'null',
        muted: true,
        title: 'анишка · предпросмотр',
        bufferSize: 4 * 1024 * 1024,
      ),
    );
    _player = player;
    _errors = player.stream.error.listen((message) {
      if (message.trim().isNotEmpty) _decodeError = message;
    });
    final dynamic native = player.platform;
    for (final entry in const {
      'vid': 'auto',
      'aid': 'no',
      'sid': 'no',
      'hwdec': 'no',
      'vf': 'scale=320:-2',
      'hr-seek': 'yes',
      'network-timeout': '5',
      'demuxer-readahead-secs': '1',
      'cache-secs': '1',
      'demuxer-max-back-bytes': '0',
    }.entries) {
      await native.setProperty(entry.key, entry.value);
    }
    return player;
  }

  @override
  Future<Uint8List?> extract(Duration position) async {
    if (_disposed) return null;
    try {
      return await _extract(position).timeout(const Duration(seconds: 8));
    } catch (error) {
      onError?.call(error);
      // Stop timed-out requests before allowing the next one to use a decoder.
      await _closePlayer();
      return null;
    }
  }

  Future<Uint8List?> _extract(Duration position) async {
    final player = await _ensurePlayer();
    if (_disposed) return null;
    final dynamic native = player.platform;
    if (!_opened) {
      await player.open(
        Media(stream.url, httpHeaders: stream.headers, start: position),
        play: false,
      );
      await _waitForFrame(native, position);
      _opened = true;
    } else {
      if (_disposed) return null;
      await native.command([
        'seek',
        (position.inMilliseconds / 1000).toStringAsFixed(3),
        'absolute+exact',
      ]);
      await _waitForFrame(native, position);
    }
    if (_disposed) return null;
    return player.screenshot(format: 'image/jpeg');
  }

  Future<void> _waitForFrame(dynamic native, Duration target) async {
    // Give mpv's asynchronous seek a chance to enter the seeking state before
    // reading it; only accept a decoded frame at the requested timestamp.
    await Future<void>.delayed(const Duration(milliseconds: 40));
    while (!_disposed) {
      if (_decodeError != null) throw StateError(_decodeError!);
      final seeking = await native.getProperty('seeking') as String;
      final time = double.tryParse(
        await native.getProperty('time-pos') as String,
      );
      final width =
          int.tryParse(await native.getProperty('video-params/w') as String) ??
          0;
      if (seeking == 'no' &&
          width > 0 &&
          time != null &&
          (time - target.inMilliseconds / 1000).abs() < 0.2) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  Future<void> _closePlayer() async {
    final player = _player;
    _player = null;
    _opened = false;
    _decodeError = null;
    await _errors?.cancel();
    _errors = null;
    await player?.dispose();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _closePlayer();
  }
}
