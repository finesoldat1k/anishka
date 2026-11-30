import 'dart:typed_data';

import '../../core/api/sources/resolved_stream.dart';
import 'frame_extractor_stub.dart'
    if (dart.library.io) 'frame_extractor_native.dart'
    as platform;

abstract interface class FrameExtractor {
  bool get supported;
  Future<Uint8List?> extract(Duration position);
  Future<void> dispose();
}

FrameExtractor createFrameExtractor(ResolvedStream stream) =>
    platform.createExtractor(stream);
