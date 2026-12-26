import 'dart:async';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/player/view_models/player_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryStore library;
  late PlaybackSettingsStore settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    library = LibraryStore(prefs);
    settings = PlaybackSettingsStore(prefs);
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
  });

  test('a release returned after disposal cannot create a player', () async {
    final response = Completer<AnimeRelease>();
    final model = PlayerViewModel(
      repository: FakeAnimeRepository()..loadRelease = (_) => response.future,
      library: library,
      settings: settings,
      releaseId: 1,
      episodeOrdinal: 1,
      embedSupported: false,
    );
    final pending = model.load();
    model.dispose();
    response.complete(animeDetails(1, playable: true).sources.single.release);
    await pending;
    expect(model.release, isNull);
    expect(model.controller, isNull);
  });

  test('player menu visibility is exposed through the view model', () {
    final model = PlayerViewModel(
      repository: FakeAnimeRepository(),
      library: library,
      settings: settings,
      releaseId: 1,
      episodeOrdinal: 1,
      embedSupported: false,
    );

    expect(model.menuOpen, isFalse);
    model.openMenu();
    expect(model.menuOpen, isTrue);
    expect(model.controlsVisible, isTrue);
    model.closeMenu();
    expect(model.menuOpen, isFalse);
    model.dispose();
  });

  test(
    'an expired direct URL reaches the resolver before scheduling recovery',
    () async {
      final response = Completer<ResolvedStream?>();
      final repository = _StreamRepository(response.future)
        ..loadRelease = (_) async =>
            animeDetails(1, playable: true).sources.single.release.copyWith(
              episodes: [
                AnimeEpisode.fromJson({
                  'id': '1',
                  'ordinal': 1,
                  'hls_1080':
                      'https://cdn.example/expired.m3u8?expires=1000000000',
                  'resolver_source': 'source',
                  'resolver_id': 'episode-1',
                }),
              ],
            );
      final model = PlayerViewModel(
        repository: repository,
        library: library,
        settings: settings,
        releaseId: 1,
        episodeOrdinal: 1,
        embedSupported: false,
      );
      var disposed = false;
      addTearDown(() {
        if (!disposed) model.dispose();
        if (!response.isCompleted) response.complete(null);
      });

      final pending = model.load();
      await pumpEventQueue();
      expect(repository.requests, [('1', '1080')]);
      expect(model.recovering, isFalse);

      model.dispose();
      disposed = true;
      response.complete(
        const ResolvedStream(url: 'https://cdn.example/fresh.m3u8'),
      );
      await pending;
      expect(model.controller, isNull);
    },
  );

  for (final providedSource in [false, true]) {
    for (final preference in [
      VideoQualityPreference.q480,
      VideoQualityPreference.q720,
      VideoQualityPreference.q1080,
    ]) {
      test(
        'initial resolution honors ${preference.quality}, provided source: $providedSource',
        () async {
          settings.setQuality(preference);
          final response = Completer<ResolvedStream?>();
          final original = animeDetails(1, playable: true).sources.single;
          final release = original.release.copyWith(
            episodes: [
              AnimeEpisode.fromJson({
                'id': '1',
                'ordinal': 1,
                'resolver_source': 'source',
                'resolver_id': 'episode-1',
              }),
            ],
          );
          final repository = _StreamRepository(response.future)
            ..loadRelease = (_) async => release;
          final model = PlayerViewModel(
            repository: repository,
            library: library,
            settings: settings,
            releaseId: 1,
            episodeOrdinal: 1,
            embedSupported: false,
            source: providedSource
                ? AnimeSource(
                    id: original.id,
                    shikimoriAnime: original.shikimoriAnime,
                    release: release,
                    voiceover: original.voiceover,
                    sourceType: original.sourceType,
                  )
                : null,
          );
          var disposed = false;
          addTearDown(() {
            if (!disposed) model.dispose();
            if (!response.isCompleted) response.complete(null);
          });

          final pending = model.load();
          await pumpEventQueue();
          expect(repository.requests, [('1', preference.quality!)]);
          expect(settings.quality, preference);
          expect(model.recovering, isFalse);

          model.dispose();
          disposed = true;
          response.complete(null);
          await pending;
          expect(model.controller, isNull);
        },
      );
    }
  }

  for (final sharedId in [false, true]) {
    test(
      'embed playback navigates episodes and saves progress, shared ID: $sharedId',
      () async {
        final original = animeDetails(1, playable: true).sources.single;
        final source = AnimeSource(
          id: original.id,
          shikimoriAnime: original.shikimoriAnime,
          release: original.release.copyWith(
            episodes: [
              for (final ordinal in [1, 2])
                AnimeEpisode.fromJson({
                  'id': sharedId ? 'shared' : '$ordinal',
                  'ordinal': ordinal,
                  'embed_url': 'https://player.example/$ordinal',
                }),
            ],
          ),
          voiceover: original.voiceover,
          sourceType: original.sourceType,
        );
        final model = PlayerViewModel(
          repository: FakeAnimeRepository(),
          library: library,
          settings: settings,
          releaseId: 1,
          episodeOrdinal: 1,
          embedSupported: true,
          source: source,
        );
        addTearDown(model.dispose);
        await model.load();
        expect(model.isEmbedPlayback, isTrue);
        expect(model.controller, isNull);
        expect(model.episode!.ordinal, 1);
        expect(model.previousEpisode, isNull);
        expect(model.nextEpisode?.ordinal, 2);

        await model.playEpisode(model.nextEpisode!);
        expect(model.episode!.ordinal, 2);
        expect(library.progressFor(1)!.episode, 2);
        expect(model.watchedEpisodes, {1});
        expect(model.previousEpisode?.ordinal, 1);
        expect(model.nextEpisode, isNull);
      },
    );
  }
}

class _StreamRepository extends FakeAnimeRepository {
  _StreamRepository(this.response);

  final Future<ResolvedStream?> response;
  final requests = <(String, String)>[];

  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) {
    requests.add((episode.id, quality));
    return response;
  }
}
