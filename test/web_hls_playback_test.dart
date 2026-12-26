@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/player_screen.dart';
import 'package:anishka/ui/player/view_models/player_view_model.dart';
import 'package:anishka/ui/player/widgets/player_buttons.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit/src/player/web/player/real.dart' as backend;
import 'package:media_kit/src/player/web/utils/hls.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

import 'support/fake_anime_repository.dart';

@JS('__anishkaHlsInstances')
external JSArray<JSObject> get _instances;

@JS('__anishkaRestoreHlsTest')
external void _restoreHlsTest();

@JS('__anishkaAdvanceHls')
external void _advanceHls(JSObject instance, double seconds);

@JS('__anishkaFailHls')
external void _failHls(JSObject instance);

@JS('__anishkaRejectSeek')
external void _rejectSeek(JSObject instance);

@JS('__anishkaHlsPlayCount')
external JSNumber get _hlsPlayCount;

@JS('__anishkaEndHls')
external void _endHls(JSObject instance);

void main() {
  setUpAll(() async {
    // A local HLS double makes these browser tests deterministic and offline.
    const script = '''
globalThis.__anishkaHlsInstances = [];
globalThis.__anishkaHlsPlayCount = 0;
const originalCanPlayType = HTMLMediaElement.prototype.canPlayType;
const originalPlay = HTMLMediaElement.prototype.play;
const originalPause = HTMLMediaElement.prototype.pause;
const originalLoad = HTMLMediaElement.prototype.load;
HTMLMediaElement.prototype.canPlayType = () => '';
HTMLMediaElement.prototype.play = function() {
  globalThis.__anishkaHlsPlayCount++;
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
  Object.defineProperty(element, 'currentTime', { configurable: true, writable: true, value: seconds });
  element.dispatchEvent(new Event('durationchange'));
  element.dispatchEvent(new Event('timeupdate'));
};
globalThis.__anishkaEndHls = (instance) => {
  instance.element.dispatchEvent(new Event('ended'));
};
globalThis.__anishkaFailHls = (instance) => {
  Object.defineProperty(instance.element, 'error', {
    configurable: true, value: { message: 'simulated connection loss' }
  });
  instance.element.dispatchEvent(new Event('error'));
};
globalThis.__anishkaRejectSeek = (instance) => {
  Object.defineProperty(instance.element, 'currentTime', {
    configurable: true,
    get: () => 0,
    set: () => { throw new Error('simulated seek failure'); }
  });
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

  for (final unusable in [
    '<html>unavailable</html>',
    'https://cdn.example/expired.m3u8?expires=1000000000',
  ]) {
    testWidgets('player opens usable HLS when 1080 is unavailable: $unusable', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs)
        ..setQuality(VideoQualityPreference.q1080);
      addTearDown(services.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final details = ShikimoriAnimeDetails.fromJson({
        'id': 42,
        'name': 'test',
      });
      final episode = AnimeEpisode.fromJson({
        'id': 'test-1',
        'ordinal': 1,
        'hls_1080': unusable,
        'hls_720': 'https://cdn.example/720.m3u8',
      });
      final source = AnimeSource(
        id: 'test:42',
        shikimoriAnime: details,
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
      final hls = _instances.toDart.last;
      expect(hls.getProperty<JSString>('url'.toJS).toDart, episode.hls720);
      _advanceHls(hls, 1);
      await _flushPlayer(tester);
      expect(find.text('восстанавливаем видео'), findsNothing);
      expect(find.text('загружаем видео'), findsNothing);
      expect(settings.quality, VideoQualityPreference.q1080);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await _flushPlayer(tester);
    });
  }

  for (final unusable in [
    '<html>unavailable</html>',
    'https://cdn.example/expired.m3u8?expires=1000000000',
  ]) {
    testWidgets(
      'quality switches retain a working stream over an unusable variant: $unusable',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final episode = AnimeEpisode.fromJson({
          'id': 'test-1',
          'ordinal': 1,
          'duration': 1440,
          'resolver_source': 'test',
          'resolver_id': 'episode-1',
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
        final repository = _StreamRepository(
          ResolvedStream(
            url: 'https://cdn.example/fresh-1080.m3u8',
            quality: '1080',
            kind: StreamKind.hls,
            variants: {
              '1080': ResolvedStream(url: unusable, quality: '1080'),
              '720': const ResolvedStream(
                url: 'https://cdn.example/720.m3u8',
                quality: '720',
                kind: StreamKind.hls,
              ),
            },
          ),
        );
        final model = PlayerViewModel(
          repository: repository,
          library: library,
          settings: settings,
          releaseId: 42,
          episodeOrdinal: 1,
          embedSupported: false,
          source: source,
        );
        addTearDown(model.dispose);
        final before = _instances.toDart.length;
        // VideoController initializes after a frame. Model notifications must
        // schedule frames just as they do while PlayerScreen is mounted.
        await tester.pumpWidget(
          ListenableBuilder(
            listenable: model,
            builder: (context, child) => const SizedBox.shrink(),
          ),
        );

        await _finishPlayerAction(tester, model.load());
        expect(_instances.toDart.length, before + 1);
        final first = _instances.toDart.last;
        _advanceHls(first, 754.125);
        await _flushPlayer(tester);

        await _finishPlayerAction(tester, model.selectQuality('720'));
        expect(_instances.toDart.length, before + 2);
        _advanceHls(_instances.toDart.last, 755.25);
        await _flushPlayer(tester);
        await _finishPlayerAction(tester, model.selectQuality('1080'));

        expect(repository.qualities, ['auto']);
        expect(_instances.toDart.length, before + 3);
        final restored = _instances.toDart.last;
        expect(
          restored.getProperty<JSString>('url'.toJS).toDart,
          repository.stream.url,
        );
        final options = restored.getProperty<JSObject>('options'.toJS);
        expect(
          options.getProperty<JSNumber>('startPosition'.toJS).toDartDouble,
          755.25,
        );
        expect(first.getProperty<JSBoolean>('destroyed'.toJS).toDart, isTrue);
        expect(model.recovering, isFalse);
        _advanceHls(restored, 756);
        await _flushPlayer(tester);
        expect(model.openingStream, isFalse);
        expect(settings.quality, VideoQualityPreference.q1080);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final (preference, initialQuality) in [
    (VideoQualityPreference.q480, '480'),
    (VideoQualityPreference.q720, '720'),
    (VideoQualityPreference.q720, '480'),
  ]) {
    testWidgets(
      'initial ${preference.quality} preference opens $initialQuality and carries into the next episode',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs)..setQuality(preference);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final episodes = [
          for (final ordinal in [1, 2])
            AnimeEpisode.fromJson({
              'id': 'test-$ordinal',
              'ordinal': ordinal,
              'duration': 1440,
              'resolver_source': 'test',
              'resolver_id': 'episode-$ordinal',
            }),
        ];
        final source = AnimeSource(
          id: 'test:42',
          shikimoriAnime: ShikimoriAnimeDetails.fromJson({
            'id': 42,
            'name': 'test',
          }),
          release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
              .copyWith(episodes: episodes),
          voiceover: const GenericVoiceover(
            id: 'test',
            title: 'test',
            subtitle: '',
            source: 'test',
          ),
          sourceType: 'test',
        );
        library.saveProgress(
          releaseId: 42,
          episode: 1,
          voice: source.voiceover.id,
          positionSeconds: 754.125,
        );
        final firstStream = ResolvedStream(
          url: 'https://cdn.example/episode-1-$initialQuality.m3u8',
          quality: initialQuality,
          kind: StreamKind.hls,
        );
        final nextStream = ResolvedStream(
          url: 'https://cdn.example/episode-2-${preference.quality}.m3u8',
          quality: preference.quality,
          kind: StreamKind.hls,
        );
        final repository = _StreamRepository(
          const ResolvedStream(
            url: 'https://cdn.example/auto-1080.m3u8',
            quality: '1080',
            kind: StreamKind.hls,
          ),
          qualityStreams: {
            (1, preference.quality!): firstStream,
            (2, preference.quality!): nextStream,
          },
        );
        final model = PlayerViewModel(
          repository: repository,
          library: library,
          settings: settings,
          releaseId: 42,
          episodeOrdinal: 1,
          embedSupported: false,
          source: source,
        );
        addTearDown(model.dispose);
        final before = _instances.toDart.length;
        await tester.pumpWidget(
          ListenableBuilder(
            listenable: model,
            builder: (context, child) => const SizedBox.shrink(),
          ),
        );

        await _finishPlayerAction(tester, model.load());
        final first = _instances.toDart.last;
        expect(first.getProperty<JSString>('url'.toJS).toDart, firstStream.url);
        final options = first.getProperty<JSObject>('options'.toJS);
        expect(
          options.getProperty<JSNumber>('startPosition'.toJS).toDartDouble,
          754.125,
        );
        expect(model.displayQuality, initialQuality);
        expect(settings.quality, preference);
        _advanceHls(first, 755);
        await _flushPlayer(tester);

        await _finishPlayerAction(
          tester,
          model.playEpisode(model.nextEpisode!),
        );
        expect(
          _instances.toDart.last.getProperty<JSString>('url'.toJS).toDart,
          nextStream.url,
        );
        expect(repository.requests, [
          (1, preference.quality!),
          (2, preference.quality!),
        ]);
        expect(_instances.toDart.length, before + 2);
        expect(model.position.value, Duration.zero);
        expect(model.displayQuality, preference.quality);
        expect(settings.quality, preference);
        expect(model.recovering, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'episodes sharing an ID open their own streams and reset duration',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final episodes = [
        for (final ordinal in [1, 2])
          AnimeEpisode.fromJson({
            'id': 'shared',
            'ordinal': ordinal,
            'duration': ordinal == 1 ? 1200 : 1800,
            'resolver_source': 'test',
            'resolver_id': 'release-42',
          }),
      ];
      final source = AnimeSource(
        id: 'test:42',
        shikimoriAnime: ShikimoriAnimeDetails.fromJson({
          'id': 42,
          'name': 'test',
        }),
        release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
            .copyWith(episodes: episodes),
        voiceover: const GenericVoiceover(
          id: 'test',
          title: 'test',
          subtitle: '',
          source: 'test',
        ),
        sourceType: 'test',
      );
      const firstStream = ResolvedStream(
        url: 'https://cdn.example/episode-1.m3u8',
        quality: '720',
        kind: StreamKind.hls,
      );
      const secondStream = ResolvedStream(
        url: 'https://cdn.example/episode-2.m3u8',
        quality: '720',
        kind: StreamKind.hls,
      );
      final repository = _StreamRepository(
        firstStream,
        ordinalStreams: {1: firstStream, 2: secondStream},
      );
      final model = PlayerViewModel(
        repository: repository,
        library: library,
        settings: settings,
        releaseId: 42,
        episodeOrdinal: 1,
        embedSupported: false,
        source: source,
      );
      addTearDown(model.dispose);
      final before = _instances.toDart.length;
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: model,
          builder: (context, child) => const SizedBox.shrink(),
        ),
      );

      await _finishPlayerAction(tester, model.load());
      _advanceHls(_instances.toDart.last, 754.125);
      await _flushPlayer(tester);
      expect(model.duration.value, const Duration(seconds: 1440));

      await _finishPlayerAction(tester, model.playEpisode(episodes[1]));
      expect(
        _instances.toDart.last.getProperty<JSString>('url'.toJS).toDart,
        secondStream.url,
      );
      expect(model.position.value, Duration.zero);
      expect(model.duration.value, const Duration(seconds: 1800));
      expect(model.previousEpisode?.ordinal, 1);
      expect(model.nextEpisode, isNull);
      expect(library.progressFor(42)?.episode, 2);

      await _finishPlayerAction(
        tester,
        model.playEpisode(model.previousEpisode!),
      );
      expect(
        _instances.toDart.last.getProperty<JSString>('url'.toJS).toDart,
        firstStream.url,
      );
      expect(_instances.toDart.length, before + 3);
      expect(repository.requests, [(1, 'auto'), (2, 'auto')]);
      expect(model.previousEpisode, isNull);
      expect(model.nextEpisode?.ordinal, 2);
      expect(model.recovering, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (fromTimeline, failSeek) in [
    (false, false),
    (false, true),
    (true, false),
    (true, true),
  ]) {
    testWidgets(
      'a late seek cannot change the next episode, timeline: $fromTimeline, failure: $failSeek',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs)
          ..setQuality(VideoQualityPreference.q720);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final episodes = [
          for (final ordinal in [1, 2])
            AnimeEpisode.fromJson({
              'id': 'test-$ordinal',
              'ordinal': ordinal,
              'duration': 1440,
              'resolver_source': 'test',
              'resolver_id': 'episode-$ordinal',
            }),
        ];
        final source = AnimeSource(
          id: 'test:42',
          shikimoriAnime: ShikimoriAnimeDetails.fromJson({
            'id': 42,
            'name': 'test',
          }),
          release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
              .copyWith(episodes: episodes),
          voiceover: const GenericVoiceover(
            id: 'test',
            title: 'test',
            subtitle: '',
            source: 'test',
          ),
          sourceType: 'test',
        );
        final secondStream = Completer<ResolvedStream?>();
        final commandGate = Completer<void>();
        addTearDown(() {
          if (!commandGate.isCompleted) commandGate.complete();
          if (!secondStream.isCompleted) secondStream.complete(null);
        });
        final repository = _StreamRepository(
          const ResolvedStream(
            url: 'https://cdn.example/episode-1.m3u8',
            quality: '720',
            kind: StreamKind.hls,
          ),
          pendingStreams: {(2, '720'): secondStream.future},
        );
        final model = PlayerViewModel(
          repository: repository,
          library: library,
          settings: settings,
          releaseId: 42,
          episodeOrdinal: 1,
          embedSupported: false,
          source: source,
        );
        addTearDown(model.dispose);
        await tester.pumpWidget(
          ListenableBuilder(
            listenable: model,
            builder: (context, child) => const SizedBox.shrink(),
          ),
        );
        await _finishPlayerAction(tester, model.load());
        final first = _instances.toDart.last;
        _advanceHls(first, 754.125);
        await _flushPlayer(tester);

        final backendPlayer =
            model.controller!.player.platform! as backend.WebPlayer;
        final blocked = backendPlayer.lock.synchronized(
          () => commandGate.future,
        );
        final seeking = fromTimeline
            ? model.endTimelineSeek(const Duration(seconds: 900))
            : model.seekTo(const Duration(seconds: 900));
        final switching = model.playEpisode(episodes[1]);
        await _flushPlayer(tester);
        expect(model.episode?.ordinal, 2);
        // The episode switch is committed before the new stream resolves.
        // Finishing the old seek must not overwrite this checkpoint.
        final switched = library.progressFor(42)!;
        expect(switched.episode, 2);
        expect(switched.positionSeconds, 0);
        expect(switched.watchedEpisodes, {1});
        if (fromTimeline) {
          model.updateTimelineSeek(const Duration(seconds: 300));
        }
        if (failSeek) _rejectSeek(first);
        commandGate.complete();
        await _finishPlayerAction(tester, seeking);
        await blocked;

        expect(repository.requests, [(1, '720'), (2, '720')]);
        expect(model.recovering, isFalse);
        expect(model.position.value, Duration.zero);
        expect(library.progressFor(42), same(switched));
        if (fromTimeline) {
          expect(model.dragPosition.value, const Duration(seconds: 300));
          await _finishPlayerAction(
            tester,
            model.endTimelineSeek(Duration.zero),
          );
        }

        // Restore a writable clock after the simulated decoder failure.
        if (failSeek) _advanceHls(first, 900);
        secondStream.complete(
          const ResolvedStream(
            url: 'https://cdn.example/episode-2.m3u8',
            quality: '720',
            kind: StreamKind.hls,
          ),
        );
        await _finishPlayerAction(tester, switching);
        expect(
          _instances.toDart.last.getProperty<JSString>('url'.toJS).toDart,
          'https://cdn.example/episode-2.m3u8',
        );
        expect(model.recovering, isFalse);
        expect(model.position.value, Duration.zero);
        expect(library.progressFor(42)?.episode, 2);
        expect(library.progressFor(42)?.positionSeconds, 0);
        expect(library.progressFor(42)?.watchedEpisodes, {1});
        expect(settings.quality, VideoQualityPreference.q720);

        // A seek belonging to the new playback still saves its progress.
        await _finishPlayerAction(
          tester,
          model.seekTo(const Duration(seconds: 20)),
        );
        expect(model.position.value, const Duration(seconds: 20));
        expect(library.progressFor(42)?.episode, 2);
        expect(library.progressFor(42)?.positionSeconds, 20);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'replay cannot start the previous episode after switching episodes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs)
        ..setQuality(VideoQualityPreference.q720);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final episodes = [
        for (final ordinal in [1, 2])
          AnimeEpisode.fromJson({
            'id': 'replay-$ordinal',
            'ordinal': ordinal,
            'duration': 1440,
            'resolver_source': 'test',
            'resolver_id': 'replay-$ordinal',
          }),
      ];
      final source = AnimeSource(
        id: 'test:42',
        shikimoriAnime: ShikimoriAnimeDetails.fromJson({
          'id': 42,
          'name': 'test',
        }),
        release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
            .copyWith(episodes: episodes),
        voiceover: const GenericVoiceover(
          id: 'test',
          title: 'test',
          subtitle: '',
          source: 'test',
        ),
        sourceType: 'test',
      );
      final secondStream = Completer<ResolvedStream?>();
      final commandGate = Completer<void>();
      addTearDown(() {
        if (!commandGate.isCompleted) commandGate.complete();
        if (!secondStream.isCompleted) secondStream.complete(null);
      });
      final repository = _StreamRepository(
        const ResolvedStream(
          url: 'https://cdn.example/replay-1.m3u8',
          quality: '720',
          kind: StreamKind.hls,
        ),
        pendingStreams: {(2, '720'): secondStream.future},
      );
      final model = PlayerViewModel(
        repository: repository,
        library: library,
        settings: settings,
        releaseId: 42,
        episodeOrdinal: 1,
        embedSupported: false,
        source: source,
      );
      addTearDown(model.dispose);
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: model,
          builder: (context, child) => const SizedBox.shrink(),
        ),
      );
      await _finishPlayerAction(tester, model.load());
      final first = _instances.toDart.last;
      _advanceHls(first, 1440);
      _endHls(first);
      await _flushPlayer(tester);
      expect(model.completed, isTrue);

      final backendPlayer =
          model.controller!.player.platform! as backend.WebPlayer;
      final blocked = backendPlayer.lock.synchronized(() => commandGate.future);
      final replaying = model.togglePlay();
      final switching = model.playEpisode(episodes[1]);
      await _flushPlayer(tester);
      expect(model.episode?.ordinal, 2);
      final playCount = _hlsPlayCount.toDartInt;

      commandGate.complete();
      await blocked;
      await _finishPlayerAction(tester, replaying);
      expect(repository.requests, [(1, '720'), (2, '720')]);
      expect(
        _hlsPlayCount.toDartInt,
        playCount,
        reason: 'the abandoned replay must not issue another play command',
      );
      expect(model.position.value, Duration.zero);
      expect(model.recovering, isFalse);

      secondStream.complete(
        const ResolvedStream(
          url: 'https://cdn.example/replay-2.m3u8',
          quality: '720',
          kind: StreamKind.hls,
        ),
      );
      await _finishPlayerAction(tester, switching);
      expect(
        _instances.toDart.last.getProperty<JSString>('url'.toJS).toDart,
        'https://cdn.example/replay-2.m3u8',
      );
      expect(model.episode?.ordinal, 2);
      expect(model.position.value, Duration.zero);
      expect(model.recovering, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final changeEpisode in [false, true]) {
    for (final failLate in [false, true]) {
      testWidgets(
        'late resolution preserves the latest selection, episode: $changeEpisode, failure: $failLate',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final library = LibraryStore(prefs);
          final settings = PlaybackSettingsStore(prefs)
            ..setQuality(VideoQualityPreference.q720);
          addTearDown(library.dispose);
          addTearDown(settings.dispose);
          final episodes = _resolvableEpisodes();
          final lateStream = Completer<ResolvedStream?>();
          addTearDown(() {
            if (!lateStream.isCompleted) lateStream.complete(null);
          });
          final latestQuality = changeEpisode ? '1080' : '480';
          final latestOrdinal = changeEpisode ? 2 : 1;
          final latestStream = ResolvedStream(
            url:
                'https://cdn.example/latest-$latestOrdinal-$latestQuality.m3u8',
            quality: latestQuality,
            kind: StreamKind.hls,
          );
          final repository = _StreamRepository(
            const ResolvedStream(
              url: 'https://cdn.example/initial-720.m3u8',
              quality: '720',
              kind: StreamKind.hls,
            ),
            qualityStreams: {(latestOrdinal, latestQuality): latestStream},
            pendingStreams: {(1, '1080'): lateStream.future},
          );
          final model = PlayerViewModel(
            repository: repository,
            library: library,
            settings: settings,
            releaseId: 42,
            episodeOrdinal: 1,
            embedSupported: false,
            source: _playbackSource(episodes),
          );
          addTearDown(model.dispose);
          await tester.pumpWidget(
            ListenableBuilder(
              listenable: model,
              builder: (context, child) => const SizedBox.shrink(),
            ),
          );
          await _finishPlayerAction(tester, model.load());
          _advanceHls(_instances.toDart.last, 754.125);
          await _flushPlayer(tester);

          final abandoned = model.selectQuality('1080');
          await _flushPlayer(tester);
          expect(repository.requests, [(1, '720'), (1, '1080')]);
          await _finishPlayerAction(
            tester,
            changeEpisode
                ? model.playEpisode(episodes[1])
                : model.selectQuality(latestQuality),
          );
          final latest = _instances.toDart.last;
          final instanceCount = _instances.toDart.length;
          final position = changeEpisode ? 0.0 : 754.125;
          expect(
            latest.getProperty<JSString>('url'.toJS).toDart,
            latestStream.url,
          );
          expect(model.position.value.inMilliseconds / 1000, position);
          _advanceHls(latest, position + 5);
          await _flushPlayer(tester);

          if (failLate) {
            lateStream.completeError(StateError('abandoned resolution failed'));
          } else {
            lateStream.complete(
              const ResolvedStream(
                url: 'https://cdn.example/abandoned-1080.m3u8',
                quality: '1080',
                kind: StreamKind.hls,
              ),
            );
          }
          await _finishPlayerAction(tester, abandoned);
          expect(_instances.toDart.length, instanceCount);
          expect(model.episode?.ordinal, latestOrdinal);
          expect(model.displayQuality, latestQuality);
          expect(settings.quality.quality, latestQuality);
          expect(model.position.value.inMilliseconds / 1000, position + 5);
          expect(library.progressFor(42)?.episode, latestOrdinal);
          expect(library.progressFor(42)?.positionSeconds, position + 5);
          expect(model.openingStream, isFalse);
          expect(model.recovering, isFalse);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  for (final failLate in [false, true]) {
    testWidgets(
      'late episode refresh cannot recover the new episode, failure: $failLate',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs)
          ..setQuality(VideoQualityPreference.q720);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final episodes = _resolvableEpisodes();
        final refresh = Completer<AnimeEpisode>();
        addTearDown(() {
          if (!refresh.isCompleted) refresh.complete(episodes.first);
        });
        final repository = _StreamRepository(
          const ResolvedStream(
            url: 'https://cdn.example/initial-720.m3u8',
            quality: '720',
            kind: StreamKind.hls,
          ),
          ordinalStreams: {
            2: const ResolvedStream(
              url: 'https://cdn.example/latest-2-720.m3u8',
              quality: '720',
              kind: StreamKind.hls,
            ),
          },
          pendingRefreshes: {1: refresh.future},
        );
        final model = PlayerViewModel(
          repository: repository,
          library: library,
          settings: settings,
          releaseId: 42,
          episodeOrdinal: 1,
          embedSupported: false,
          source: _playbackSource(episodes),
        );
        addTearDown(model.dispose);
        await tester.pumpWidget(
          ListenableBuilder(
            listenable: model,
            builder: (context, child) => const SizedBox.shrink(),
          ),
        );
        await _finishPlayerAction(tester, model.load());
        final first = _instances.toDart.last;
        _advanceHls(first, 754.125);
        await _flushPlayer(tester);
        _failHls(first);
        await _flushPlayer(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(repository.refreshRequests, [1]);
        expect(model.recovering, isTrue);

        await _finishPlayerAction(tester, model.playEpisode(episodes[1]));
        final latest = _instances.toDart.last;
        final instanceCount = _instances.toDart.length;
        _advanceHls(latest, 20.25);
        await _flushPlayer(tester);
        if (failLate) {
          refresh.completeError(StateError('abandoned refresh failed'));
        } else {
          refresh.complete(
            episodes.first.copyWith(
              hls720: 'https://cdn.example/abandoned-refresh.m3u8',
            ),
          );
        }
        await _flushPlayer(tester);
        await tester.pump(const Duration(seconds: 2));
        await _flushPlayer(tester);

        expect(_instances.toDart.length, instanceCount);
        expect(model.release?.episodes.first, same(episodes.first));
        expect(model.episode?.ordinal, 2);
        expect(model.position.value, const Duration(milliseconds: 20250));
        expect(library.progressFor(42)?.episode, 2);
        expect(library.progressFor(42)?.positionSeconds, 20.25);
        expect(model.recovering, isFalse);
        expect(repository.refreshRequests, [1]);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final nextFromTimeline in [false, true]) {
    testWidgets(
      'a late timeline seek preserves a newer drag, timeline: $nextFromTimeline',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final library = LibraryStore(prefs);
        final settings = PlaybackSettingsStore(prefs);
        addTearDown(library.dispose);
        addTearDown(settings.dispose);
        final model = PlayerViewModel(
          repository: _StreamRepository(
            const ResolvedStream(
              url: 'https://cdn.example/drag-720.m3u8',
              quality: '720',
              kind: StreamKind.hls,
            ),
          ),
          library: library,
          settings: settings,
          releaseId: 42,
          episodeOrdinal: 1,
          embedSupported: false,
          source: _playbackSource(_resolvableEpisodes()),
        );
        addTearDown(model.dispose);
        await tester.pumpWidget(
          ListenableBuilder(
            listenable: model,
            builder: (context, child) => const SizedBox.shrink(),
          ),
        );
        await _finishPlayerAction(tester, model.load());
        _advanceHls(_instances.toDart.last, 754.125);
        await _flushPlayer(tester);

        final commandGate = Completer<void>();
        addTearDown(() {
          if (!commandGate.isCompleted) commandGate.complete();
        });
        final backendPlayer =
            model.controller!.player.platform! as backend.WebPlayer;
        final blocked = backendPlayer.lock.synchronized(
          () => commandGate.future,
        );
        model.startTimelineSeek();
        model.updateTimelineSeek(const Duration(seconds: 900));
        final previous = model.endTimelineSeek(const Duration(seconds: 900));
        if (nextFromTimeline) {
          model.startTimelineSeek();
          model.updateTimelineSeek(const Duration(seconds: 300));
        } else {
          model.startSeekGesture();
          model.updateSeekGesture(-50, 300);
        }
        final target = model.dragPosition.value;
        expect(target, isNotNull);
        commandGate.complete();
        await blocked;
        await _finishPlayerAction(tester, previous);

        expect(model.dragPosition.value, target);
        if (nextFromTimeline) {
          await _finishPlayerAction(tester, model.endTimelineSeek(target!));
        } else {
          model.endSeekGesture();
          await tester.pump(const Duration(milliseconds: 450));
          await _flushPlayer(tester);
        }
        expect(model.dragPosition.value, isNull);
        expect(model.position.value, target);
        expect(
          library.progressFor(42)?.positionSeconds,
          target!.inMilliseconds / 1000,
        );
        expect(model.recovering, isFalse);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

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

Future<void> _finishPlayerAction(
  WidgetTester tester,
  Future<void> action,
) async {
  var finished = false;
  final result = action.whenComplete(() => finished = true);
  for (var frame = 0; frame < 100 && !finished; frame++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  expect(
    finished,
    isTrue,
    reason: 'playback action did not finish after pumping frames',
  );
  await result;
  await _flushPlayer(tester);
}

List<AnimeEpisode> _resolvableEpisodes() => [
  for (final ordinal in [1, 2])
    AnimeEpisode.fromJson({
      'id': 'race-$ordinal',
      'ordinal': ordinal,
      'duration': 1440,
      'resolver_source': 'test',
      'resolver_id': 'race-$ordinal',
    }),
];

AnimeSource _playbackSource(List<AnimeEpisode> episodes) => AnimeSource(
  id: 'test:42',
  shikimoriAnime: ShikimoriAnimeDetails.fromJson({'id': 42, 'name': 'test'}),
  release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
      .copyWith(episodes: episodes),
  voiceover: const GenericVoiceover(
    id: 'test',
    title: 'test',
    subtitle: '',
    source: 'test',
  ),
  sourceType: 'test',
);

class _StreamRepository extends FakeAnimeRepository {
  _StreamRepository(
    this.stream, {
    this.ordinalStreams = const {},
    this.qualityStreams = const {},
    this.pendingStreams = const {},
    this.pendingRefreshes = const {},
  });

  final ResolvedStream stream;
  final Map<int, ResolvedStream> ordinalStreams;
  final Map<(int, String), ResolvedStream> qualityStreams;
  final Map<(int, String), Future<ResolvedStream?>> pendingStreams;
  final Map<int, Future<AnimeEpisode>> pendingRefreshes;
  final requests = <(int, String)>[];
  final refreshRequests = <int>[];
  List<String> get qualities => [for (final request in requests) request.$2];

  @override
  Future<AnimeEpisode> refreshPlaybackEpisode(
    AnimeEpisode episode, {
    AnimeSource? source,
    required int releaseId,
  }) async {
    refreshRequests.add(episode.ordinal);
    return pendingRefreshes[episode.ordinal] ?? episode;
  }

  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    requests.add((episode.ordinal, quality));
    final pending = pendingStreams[(episode.ordinal, quality)];
    if (pending != null) return pending;
    return qualityStreams[(episode.ordinal, quality)] ??
        ordinalStreams[episode.ordinal] ??
        stream;
  }
}
