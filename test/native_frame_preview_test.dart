import 'dart:io';
import 'dart:ui' as ui;

import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/services/playback/frame_extractor_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

/// Optional real libmpv check. Supply a six-second red/green/blue video using
/// ANISHKA_PREVIEW_FIXTURE. Ordinary unit/widget tests need no native libraries.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = Platform.environment['ANISHKA_PREVIEW_FIXTURE'];
  test(
    'native preview decodes the requested frame without a video surface',
    () async {
      MediaKit.ensureInitialized();
      final extractor = NativeFrameExtractor(ResolvedStream(url: fixture!));
      addTearDown(extractor.dispose);

      for (final sample in [(1, 0), (3, 1), (5, 2), (1, 0)]) {
        final jpeg = await extractor.extract(Duration(seconds: sample.$1));
        expect(jpeg, isNotNull, reason: 'frame at ${sample.$1}s');
        final codec = await ui.instantiateImageCodec(jpeg!);
        final frame = await codec.getNextFrame();
        final pixels = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        expect(frame.image.width, 320);
        final offset =
            (frame.image.width * (frame.image.height ~/ 2) +
                frame.image.width ~/ 2) *
            4;
        final rgb = [for (var i = 0; i < 3; i++) pixels!.getUint8(offset + i)];
        final channel = sample.$2;
        expect(rgb[channel], greaterThan(80));
        for (var i = 0; i < 3; i++) {
          if (i != channel) expect(rgb[channel], greaterThan(rgb[i] + 50));
        }
        frame.image.dispose();
        codec.dispose();
      }
    },
    skip: fixture == null,
  );
}
