@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:anishka/core/models/anime_episode.dart';
import 'package:anishka/core/models/anime_release.dart';
import 'package:anishka/core/models/anime_source.dart';
import 'package:anishka/core/models/shikimori_anime.dart';
import 'package:anishka/core/models/voiceover.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/core/storage/library_store.dart';
import 'package:anishka/core/storage/playback_settings_store.dart';
import 'package:anishka/core/theme/app_theme.dart';
import 'package:anishka/features/player/player_screen.dart';
import 'package:anishka/features/player/player_controls.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit/src/player/web/player/real.dart' as backend;
import 'package:media_kit/src/player/web/utils/hls.dart';
import 'package:web/web.dart' as web;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

@JS('__anishkaHlsInstances')
external JSArray<JSObject> get _instances;

@JS('__anishkaRestoreHlsTest')
external void _restoreHlsTest();

@JS('__anishkaAdvanceHls')
external void _advanceHls(JSObject instance, double seconds);

@JS('__anishkaFailHls')
external void _failHls(JSObject instance);

void main() {
  setUpAll(() async {
    // A local HLS double makes these browser tests deterministic and offline.
    const script = '''
globalThis.__anishkaHlsInstances = [];
const originalCanPlayType = HTMLMediaElement.prototype.canPlayType;
const originalPlay = HTMLMediaElement.prototype.play;
const originalPause = HTMLMediaElement.prototype.pause;
const originalLoad = HTMLMediaElement.prototype.load;
HTMLMediaElement.prototype.canPlayType = () => '';
HTMLMediaElement.prototype.play = function() {
  this.dispatchEvent(new Event('play'));
  return Promise.resolve();
};
HTMLMediaElement.prototype.pause = function() {
  this.dispatchEvent(new Event('pause'));
};
HTMLMediaElement.prototype.load = function() {};
globalThis.__anishkaRestoreHlsTest = () => {
  HTMLMediaElement.prototype.canPlayType = originalCanPlayType;
  HTMLMediaElement.prototype.play = originalPlay;
  HTMLMediaElement.prototype.pause = originalPause;
  HTMLMediaElement.prototype.load = originalLoad;
};
globalThis.__anishkaAdvanceHls = (instance, seconds) => {
  const element = instance.element;
  Object.defineProperty(element, 'duration', { configurable: true, value: 1440 });
  Object.defineProperty(element, 'currentTime', { configurable: true, value: seconds });
  element.dispatchEvent(new Event('durationchange'));
  element.dispatchEvent(new Event('timeupdate'));
};
globalThis.__anishkaFailHls = (instance) => {
  Object.defineProperty(instance.element, 'error', {
    configurable: true, value: { message: 'simulated connection loss' }
  });
  instance.element.dispatchEvent(new Event('error'));
};
globalThis.Hls = class {
  static isSupported() { return true; }
  constructor(options) {
    this.options = options;
    this.destroyed = false;
    this.audioTracks = [];
    this.subtitleTracks = [];
    this.audioTrack = -1;
    this.subtitleTrack = -1;
    this.handlers = {};
    globalThis.__anishkaHlsInstances.push(this);
  }
  loadSource(url) { this.url = url; }
  on(event, handler) { this.handlers[event] = handler; }
  emit(event) { this.handlers[event]?.(event, {}); }
  attachMedia(element) { this.element = element; }
  destroy() { this.destroyed = true; this.element = null; }
};
''';
    await HLS.ensureInitialized(
      hls: Uri.dataFromString(script, mimeType: 'text/javascript').toString(),
    );
  });
  tearDownAll(() => _restoreHlsTest());

  test(
    'HLS retries and quality switches pass the precise resume timestamp',
    () async {
      final player = backend.WebPlayer(
        configuration: const PlayerConfiguration(),
      );
      addTearDown(player.dispose);

      for (final quality in ['720', '1080']) {
        await player.open(
          Media(
            'https://cdn.example/$quality.m3u8',
            start: const Duration(minutes: 12, seconds: 34, milliseconds: 125),
          ),
          play: false,
        );
        final options = _instances.toDart.last.getProperty<JSObject>(
          'options'.toJS,
        );
        expect(
          options.getProperty<JSNumber>('startPosition'.toJS).toDartDouble,
          754.125,
        );
      }
    },
  );

  test(
    'reopening, stopping and disposing destroy the old HLS loader',
    () async {
      final player = backend.WebPlayer(
        configuration: const PlayerConfiguration(),
      );
      await player.open(Media('https://cdn.example/first.m3u8'), play: false);
      final first = _instances.toDart.last;
      expect(first.getProperty<JSBoolean>('destroyed'.toJS).toDart, isFalse);

      await player.open(Media('https://cdn.example/second.m3u8'), play: false);
      final second = _instances.toDart.last;
      expect(first.getProperty<JSBoolean>('destroyed'.toJS).toDart, isTrue);
      expect(second.getProperty<JSBoolean>('destroyed'.toJS).toDart, isFalse);

      await player.stop();
      expect(second.getProperty<JSBoolean>('destroyed'.toJS).toDart, isTrue);

      await player.open(Media('https://cdn.example/third.m3u8'), play: false);
      final third = _instances.toDart.last;
      await player.dispose();
      expect(third.getProperty<JSBoolean>('destroyed'.toJS).toDart, isTrue);
    },
  );

  test('web exposes HLS languages and switches audio and subtitles', () async {
    final player = backend.WebPlayer(
      configuration: const PlayerConfiguration(),
    );
    addTearDown(player.dispose);
    await player.open(Media('https://cdn.example/languages.m3u8'), play: false);
    final hls = _instances.toDart.last;
    hls.setProperty(
      'audioTracks'.toJS,
      [
        {'name': 'Original', 'lang': 'ja'},
        {'name': 'English dub', 'lang': 'en'},
      ].jsify(),
    );
    hls.setProperty(
      'subtitleTracks'.toJS,
      [
        {'name': 'Русские', 'lang': 'ru'},
        {'name': 'English', 'lang': 'en'},
      ].jsify(),
    );
    hls.callMethod<JSAny?>('emit'.toJS, 'hlsManifestParsed'.toJS);
    expect(
      player.state.tracks.audio.map((track) => track.language),
      containsAll(['ja', 'en']),
    );
    expect(
      player.state.tracks.subtitle.map((track) => track.language),
      containsAll(['ru', 'en']),
    );
    await player.setAudioTrack(player.state.tracks.audio.last);
    expect(hls.getProperty<JSNumber>('audioTrack'.toJS).toDartInt, 1);
    await player.setSubtitleTrack(player.state.tracks.subtitle.last);
    expect(hls.getProperty<JSNumber>('subtitleTrack'.toJS).toDartInt, 1);
    expect(hls.getProperty<JSBoolean>('subtitleDisplay'.toJS).toDart, isTrue);
    await player.setSubtitleTrack(SubtitleTrack.no());
    expect(hls.getProperty<JSNumber>('subtitleTrack'.toJS).toDartInt, -1);
    expect(hls.getProperty<JSBoolean>('subtitleDisplay'.toJS).toDart, isFalse);
    expect(player.state.track.subtitle.id, 'no');
  });

  test('external web subtitles are replaced and actually disabled', () async {
    final player = backend.WebPlayer(
      configuration: const PlayerConfiguration(),
    );
    addTearDown(player.dispose);
    await player.open(Media('https://cdn.example/episode.mp4'), play: false);
    web.document.body!.append(player.element);
    const captions = 'WEBVTT\n\n00:00:00.000 --> 00:00:03.000\nhello\n';
    await player.setSubtitleTrack(
      SubtitleTrack.data(captions, title: 'English', language: 'en'),
    );
    final first =
        player.element.querySelector('track')! as web.HTMLTrackElement;
    expect(first.track.mode, 'showing');
    expect(player.element.querySelectorAll('track').length, 1);
    await player.setSubtitleTrack(
      SubtitleTrack.data(captions, title: 'Русские', language: 'ru'),
    );
    expect(player.element.querySelectorAll('track').length, 1);
    expect(first.isConnected, isFalse);
    await player.setSubtitleTrack(SubtitleTrack.no());
    expect(player.element.querySelectorAll('track').length, 0);
    expect(player.state.track.subtitle.id, 'no');
  });

  testWidgets(
    'player shows loading and automatically resumes after a stream error',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs);
      addTearDown(services.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);

      final episode = AnimeEpisode.fromJson({
        'id': 'test-1',
        'ordinal': 1,
        'duration': 1440,
        'hls_1080': 'https://cdn.example/episode.m3u8',
      });
      final source = AnimeSource(
        id: 'test:42',
        shikimoriAnime: ShikimoriAnimeDetails.fromJson({
          'id': 42,
          'name': 'test',
        }),
        release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
            .copyWith(episodes: [episode]),
        voiceover: const GenericVoiceover(
          id: 'test',
          title: 'test',
          subtitle: '',
          source: 'test',
        ),
        sourceType: 'test',
      );
      final before = _instances.toDart.length;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: services),
            ChangeNotifierProvider.value(value: library),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: PlayerScreen(
              releaseId: 42,
              episodeOrdinal: 1,
              source: source,
            ),
          ),
        ),
      );
      await _flushPlayer(tester);
      expect(_instances.toDart.length, before + 1);
      expect(find.text('загружаем видео'), findsOneWidget);

      final first = _instances.toDart.last;
      _advanceHls(first, 754.125);
      await _flushPlayer(tester);
      expect(find.text('загружаем видео'), findsNothing);

      // Navigation is part of the same translucent overlay as the controls.
      final back = find.byTooltip('назад');
      expect(back.hitTestable(), findsOneWidget);
      final backButton = tester.widget<TextButton>(
        find.descendant(
          of: find.ancestor(
            of: back,
            matching: find.byType(PlayerControlButton),
          ),
          matching: find.byType(TextButton),
        ),
      );
      expect(
        backButton.style!.backgroundColor!.resolve({}),
        Colors.white.withValues(alpha: 0.06),
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 250));
      expect(back.hitTestable(), findsNothing);
      expect(find.byTooltip('настройки видео').hitTestable(), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(400, 300));
      await mouse.moveTo(const Offset(420, 300));
      await tester.pump(const Duration(milliseconds: 250));
      expect(back.hitTestable(), findsOneWidget);
      await mouse.removePointer();

      _failHls(first);
      await _flushPlayer(tester);
      expect(find.text('восстанавливаем видео'), findsOneWidget);
      expect(find.textContaining('не удалось'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await _flushPlayer(tester);
      expect(_instances.toDart.length, before + 2);
      final resumed = _instances.toDart.last;
      final options = resumed.getProperty<JSObject>('options'.toJS);
      expect(
        options.getProperty<JSNumber>('startPosition'.toJS).toDartDouble,
        754.125,
      );
      expect(first.getProperty<JSBoolean>('destroyed'.toJS).toDart, isTrue);

      _advanceHls(resumed, 755);
      await _flushPlayer(tester);
      expect(find.text('восстанавливаем видео'), findsNothing);
      expect(find.text('загружаем видео'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayer(tester);
    },
  );
}

Future<void> _flushPlayer(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
}
