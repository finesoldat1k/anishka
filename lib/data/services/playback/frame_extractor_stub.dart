import 'dart:typed_data';

import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/playback/frame_extractor.dart';

FrameExtractor createExtractor(ResolvedStream stream) =>
    _UnsupportedExtractor();

/// Cross-origin embeds/canvas cannot provide trustworthy timestamped frames.
class _UnsupportedExtractor implements FrameExtractor {
  @override
  bool get supported => false;
  @override
  Future<Uint8List?> extract(Duration position) async => null;
  @override
  Future<void> dispose() async {}
}
