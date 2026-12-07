@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/src/player/web/utils/hls.dart';

void main() {
  test('bundled HLS loads and exposes the player interop API', () async {
    const assets = String.fromEnvironment('ANISHKA_BROWSER_ASSETS');
    expect(
      assets,
      isNotEmpty,
      reason: 'Run this test with python3 tool/check_browser_hls.py',
    );
    await HLS.ensureInitialized(hls: '$assets${HLS.kHLSAsset}');
    final constructor = globalContext.getProperty<JSObject>('Hls'.toJS);
    expect(
      constructor.getProperty<JSString>('version'.toJS).toDart,
      HLS.kHLSVersion,
    );
    expect(isHLSSupported(), isTrue);

    final loader = Hls(HlsOptions(startPosition: 3.125));
    addTearDown(() => loader.destroy());
    expect(loader.audioTracks.toDart, isEmpty);
    expect(loader.subtitleTracks.toDart, isEmpty);
    expect(loader.audioTrack, -1);
    expect(loader.subtitleTrack, -1);
  });
}
