import 'dart:async';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

AnimeRelease release(int id, {String name = 'тестовое аниме'}) {
  return AnimeRelease.fromSnapshot({
    'id': id,
    'alias': 'release-$id',
    'name': name,
    'poster': '/storage/$id.jpg',
    'is_ongoing': false,
    'episodes_total': 12,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<LibraryStore> openLibrary(SharedPreferences prefs) =>
      LibraryStore.open(prefs, files: BrowserAppDataFiles(prefs));

  test('stores statuses, favorites and progress', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = LibraryStore(prefs);
    final anime = release(1);

    expect(store.all, isEmpty);
    expect(store.isFavorite(anime.id), isFalse);
    expect(store.statusOf(anime.id), isNull);

    store.setStatus(anime, CollectionStatus.watching);
    expect(store.statusOf(anime.id), CollectionStatus.watching);
    expect(store.countStatus(CollectionStatus.watching), 1);
    expect(store.byStatus(CollectionStatus.watching).single.anime.id, 1);

    store.toggleFavorite(anime);
    expect(store.isFavorite(anime.id), isTrue);
    expect(store.countFavorites(), 1);
    expect(store.all, hasLength(1));

    store.saveProgress(releaseId: anime.id, episode: 4, voice: 'anilibria');
    expect(store.lastEpisodeFor(anime.id), 4);
    expect(store.voiceFor(anime.id), 'anilibria');
    expect(store.progressFor(anime.id)?.episode, 4);

    store.setStatus(anime, null);
    expect(store.statusOf(anime.id), isNull);
    expect(store.isFavorite(anime.id), isTrue);
    expect(store.all, hasLength(1));

    store.toggleFavorite(anime);
    expect(store.all, isEmpty);
  });

  test(
    'moves entries between collection statuses without duplicates',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = LibraryStore(prefs);
      final anime = release(2);

      store.setStatus(anime, CollectionStatus.planned);
      store.setStatus(anime, CollectionStatus.watching);
      store.setStatus(anime, CollectionStatus.completed);

      expect(store.all, hasLength(1));
      expect(store.countStatus(CollectionStatus.planned), 0);
      expect(store.countStatus(CollectionStatus.watching), 0);
      expect(store.countStatus(CollectionStatus.completed), 1);
      expect(store.statusOf(anime.id), CollectionStatus.completed);
    },
  );

  test('restores library and progress from browser files', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await openLibrary(prefs);
    final anime = release(3, name: 'сохранённое аниме');

    store.setStatus(anime, CollectionStatus.planned);
    store.toggleFavorite(anime);
    store.saveProgress(releaseId: anime.id, episode: 2, voice: 'anilibria');

    await store.flush();
    final restored = await openLibrary(prefs);
    final entry = restored.entryFor(anime.id);

    expect(entry, isNotNull);
    expect(entry!.anime.displayTitle, 'сохранённое аниме');
    expect(entry.status, CollectionStatus.planned);
    expect(entry.favorite, isTrue);
    expect(restored.lastEpisodeFor(anime.id), 2);
  });

  test('notifies listeners only when state changes', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = LibraryStore(prefs);
    final anime = release(4);
    var notifications = 0;

    store.addListener(() => notifications++);
    store.setStatus(anime, CollectionStatus.watching);
    expect(notifications, 1);

    store.setStatus(anime, CollectionStatus.watching);
    expect(notifications, 2);

    store.saveProgress(releaseId: anime.id, episode: 1, voice: 'anilibria');
    expect(notifications, 3);

    store.saveProgress(releaseId: anime.id, episode: 1, voice: 'anilibria');
    expect(notifications, 3);
  });

  test(
    'temporary snapshot and playable release share one library entry',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = LibraryStore(prefs);
      final temporary = AnimeRelease.fromSnapshot({
        'id': -7,
        'shikimori_id': 7,
        'alias': 'temporary',
        'name': 'временный снапшот',
        'is_ongoing': true,
        'episodes_total': 12,
      });
      final playable = AnimeRelease.fromSnapshot({
        'id': 7,
        'shikimori_id': 7,
        'alias': 'release-7',
        'name': 'настоящий релиз',
        'is_ongoing': true,
        'episodes_total': 12,
      });

      store.toggleFavorite(temporary);
      expect(store.isFavorite(7), isTrue);
      expect(store.entryFor(-7), isNull);
      expect(store.countFavorites(), 1);

      store.syncSnapshot(playable);
      expect(store.entryFor(7)!.anime.id, 7);
      expect(store.entryFor(7)!.anime.displayTitle, 'настоящий релиз');

      store.setStatus(playable, CollectionStatus.watching);
      expect(store.countFavorites(), 1);
      expect(store.statusOf(7), CollectionStatus.watching);

      store.toggleFavorite(playable);
      expect(store.isFavorite(7), isFalse);
      expect(store.statusOf(7), CollectionStatus.watching);
    },
  );

  test('loads legacy negative-id entries under the canonical id', () async {
    SharedPreferences.setMockInitialValues({
      'anishka.library.v1':
          '[{"anime":{"id":-9,"shikimori_id":9,"alias":"legacy",'
          '"name":"старая запись","is_ongoing":false,"episodes_total":12},'
          '"status":"planned","favorite":true,'
          '"updated_at":"2026-01-01T00:00:00.000"},'
          '{"anime":{"id":9,"shikimori_id":9,"alias":"fresh",'
          '"name":"новая запись","is_ongoing":false,"episodes_total":12},'
          '"status":null,"favorite":false,'
          '"updated_at":"2026-02-01T00:00:00.000"}]',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = LibraryStore(prefs);

    expect(store.isFavorite(9), isTrue);
    expect(store.statusOf(9), CollectionStatus.planned);
    expect(store.entryFor(-9), isNull);
    expect(store.all.length, 1);
  });

  test(
    'watched ordinals survive switching voices, restarts and merging backups',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = await openLibrary(prefs);
      addTearDown(store.dispose);
      final episodes = [
        for (final n in [15, 9, 12, 10])
          AnimeEpisode.fromJson({
            'id': '$n',
            'ordinal': n,
            if (n != 10) 'hls_720': 'https://cdn.example/$n.m3u8',
          }),
      ];
      store.saveProgress(releaseId: 42, episode: 9, voice: 'a', watched: true);
      expect(store.progressFor(42)!.continuationIn(episodes), 12);
      final legacy = store.progressFor(42)!.toJson()
        ..remove('episode_completed');
      expect(WatchProgress.fromJson(legacy)!.continuationIn(episodes), 12);
      store.saveProgress(
        releaseId: -42,
        episode: 12,
        voice: 'b',
        positionSeconds: 300,
      );
      await store.flush();
      final restored = await openLibrary(prefs);
      addTearDown(restored.dispose);
      expect(restored.progressFor(42)!.watchedEpisodes, {9});
      expect(restored.progressFor(42)!.continuationIn(episodes), 12);
      expect(restored.progressFor(41), isNull);
      await restored.importBackup(
        LibraryImportSnapshot(
          entries: const {},
          progress: {
            42: WatchProgress(
              episode: 3,
              voice: 'old',
              watchedEpisodes: const {1, 3},
              updatedAt: DateTime(2010),
            ),
          },
        ),
        replace: false,
      );
      final progress = restored.progressFor(42)!;
      expect(progress.voice, 'b');
      expect(progress.positionSeconds, 300);
      expect(progress.watchedEpisodes, {1, 3, 9});
      expect(() => progress.watchedEpisodes.add(2), throwsUnsupportedError);
      expect(
        WatchProgress.fromJson({
          ...progress.toJson(),
          'watched_episodes': [1, -2],
        }),
        isNull,
      );
    },
  );

  test('progress uses canonical id and keeps playback position', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = await openLibrary(prefs);

    store.saveProgress(
      releaseId: -9,
      episode: 5,
      voice: 'voice',
      positionSeconds: 123.75,
    );

    expect(store.progressFor(9)?.episode, 5);
    expect(store.progressFor(-9)?.positionSeconds, 123.75);
    expect(store.lastEpisodeFor(-9), 5);

    await store.flush();
    final restored = await openLibrary(prefs);
    expect(restored.progressFor(9)?.episode, 5);
    expect(restored.progressFor(9)?.positionSeconds, 123.75);
  });

  test('migrates legacy negative progress keys on load', () async {
    SharedPreferences.setMockInitialValues({
      'anishka.progress.v1':
          '{"-11":{"episode":2,"voice":"legacy",'
          '"updated_at":"2026-01-01T00:00:00.000","position_seconds":42.5}}',
    });
    final store = LibraryStore(await SharedPreferences.getInstance());

    expect(store.progressFor(11)?.episode, 2);
    expect(store.progressFor(11)?.positionSeconds, 42.5);
    expect(store.progressFor(-11)?.episode, 2);
  });

  test('rejects non-finite or out-of-range playback positions', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = LibraryStore(prefs);

    store.saveProgress(
      releaseId: 1,
      episode: 1,
      voice: 'voice',
      positionSeconds: double.nan,
    );
    store.saveProgress(
      releaseId: 1,
      episode: 1,
      voice: 'voice',
      positionSeconds: const Duration(days: 8).inSeconds.toDouble(),
    );

    expect(store.progressFor(1), isNull);
  });

  test('libraryId prefers shikimoriId over temporary negative id', () {
    final temporary = AnimeRelease.fromSnapshot({
      'id': -3,
      'shikimori_id': 3,
      'alias': 'x',
      'name': 'x',
    });
    final playable = release(3);

    expect(temporary.libraryId, 3);
    expect(playable.libraryId, 3);
    expect(release(-2).libraryId, -2);
  });

  test(
    'collection snapshots are reused across reads and progress updates',
    () async {
      final store = LibraryStore(await SharedPreferences.getInstance());
      addTearDown(store.dispose);
      final anime = release(1);
      store.setStatus(anime, CollectionStatus.watching);
      store.toggleFavorite(anime);
      final all = store.all;
      final favorites = store.favorites();
      final watching = store.byStatus(CollectionStatus.watching);
      var notifications = 0;
      store.addListener(() => notifications++);

      store.saveProgress(
        releaseId: 1,
        episode: 2,
        voice: 'voice',
        positionSeconds: 42,
      );

      expect(notifications, 1);
      expect(store.progressFor(1)?.positionSeconds, 42);
      expect(store.all, same(all));
      expect(store.favorites(), same(favorites));
      expect(store.byStatus(CollectionStatus.watching), same(watching));
      expect(store.countFavorites(), 1);
      expect(store.countStatus(CollectionStatus.watching), 1);
    },
  );

  test('collection snapshots cannot be mutated by consumers', () async {
    final store = LibraryStore(await SharedPreferences.getInstance());
    addTearDown(store.dispose);
    store.setStatus(release(1), CollectionStatus.watching);
    store.toggleFavorite(release(1));

    expect(() => store.all.clear(), throwsUnsupportedError);
    expect(() => store.favorites().clear(), throwsUnsupportedError);
    expect(
      () => store.byStatus(CollectionStatus.watching).clear(),
      throwsUnsupportedError,
    );
    expect(store.countStatus(CollectionStatus.watching), 1);
    expect(store.countFavorites(), 1);
  });

  test('stored anime is isolated from mutable release collections', () async {
    final store = LibraryStore(await SharedPreferences.getInstance());
    addTearDown(store.dispose);
    final genres = ['action'];
    final episodes = <AnimeEpisode>[];
    final headers = {'Referer': 'https://provider.example/before'};
    final subtitleHeaders = {'Authorization': 'before'};
    final subtitles = [
      SubtitleSource(
        url: 'https://provider.example/subtitles.vtt',
        title: 'Русские субтитры',
        headers: subtitleHeaders,
      ),
    ];
    episodes.add(
      AnimeEpisode(
        id: 'episode-1',
        ordinal: 1,
        name: 'Серия 1',
        hls480: null,
        hls720: 'https://provider.example/episode.m3u8',
        hls1080: null,
        durationSeconds: null,
        previewPath: null,
        openingStart: null,
        openingStop: null,
        endingStart: null,
        endingStop: null,
        sortOrder: 1,
        streamHeaders: headers,
        subtitles: subtitles,
      ),
    );
    final anime = release(1).copyWith(genres: genres, episodes: episodes);

    store.setStatus(anime, CollectionStatus.watching);
    genres.add('comedy');
    episodes.clear();
    headers['Referer'] = 'https://provider.example/after';
    subtitleHeaders['Authorization'] = 'after';
    subtitles.clear();

    final stored = store.entryFor(1)!.anime;
    expect(stored.genres, ['action']);
    expect(stored.episodes, hasLength(1));
    expect(
      stored.episodes.single.streamHeaders['Referer'],
      'https://provider.example/before',
    );
    expect(
      stored.episodes.single.subtitles.single.headers['Authorization'],
      'before',
    );
    expect(() => stored.genres.clear(), throwsUnsupportedError);
    expect(() => stored.episodes.clear(), throwsUnsupportedError);
    expect(
      () => stored.episodes.single.streamHeaders.clear(),
      throwsUnsupportedError,
    );
    expect(
      () => stored.episodes.single.subtitles.single.headers.clear(),
      throwsUnsupportedError,
    );
  });

  test(
    'merged backup releases are isolated from their source collections',
    () async {
      final store = LibraryStore(await SharedPreferences.getInstance());
      addTearDown(store.dispose);
      store.setStatus(release(7), CollectionStatus.watching);
      final genres = ['new genre'];
      final importedAnime = release(7).copyWith(genres: genres);
      await store.importBackup(
        LibraryImportSnapshot(
          entries: {
            7: LibraryEntry(
              anime: importedAnime,
              status: CollectionStatus.completed,
              favorite: false,
              updatedAt: DateTime.utc(2030),
            ),
          },
          progress: const {},
        ),
        replace: false,
      );
      genres.add('late mutation');

      final stored = store.entryFor(7)!;
      expect(stored.anime.genres, ['new genre']);
      expect(stored.status, CollectionStatus.completed);
      expect(() => stored.anime.genres.clear(), throwsUnsupportedError);
    },
  );

  test(
    'entry changes refresh every collection while preserving old snapshots',
    () async {
      final store = LibraryStore(await SharedPreferences.getInstance());
      addTearDown(store.dispose);
      await store.importBackup(
        LibraryImportSnapshot(
          entries: {
            1: LibraryEntry(
              anime: release(1),
              status: CollectionStatus.watching,
              favorite: true,
              updatedAt: DateTime.utc(2026, 1, 1),
            ),
            2: LibraryEntry(
              anime: release(2),
              status: CollectionStatus.planned,
              favorite: true,
              updatedAt: DateTime.utc(2026, 1, 2),
            ),
          },
          progress: const {},
        ),
        replace: true,
      );
      final previous = store.all;
      final previousWatching = store.byStatus(CollectionStatus.watching);
      expect(previous.map((entry) => entry.anime.id), [2, 1]);

      store.setStatus(release(1), CollectionStatus.completed);

      expect(store.all.map((entry) => entry.anime.id), [1, 2]);
      expect(store.byStatus(CollectionStatus.watching), isEmpty);
      expect(store.byStatus(CollectionStatus.completed).single.anime.id, 1);
      expect(store.countStatus(CollectionStatus.planned), 1);
      expect(store.countFavorites(), 2);
      expect(previous.map((entry) => entry.anime.id), [2, 1]);
      expect(previousWatching.single.status, CollectionStatus.watching);

      store.toggleFavorite(release(1));
      expect(store.favorites().single.anime.id, 2);
      store.setStatus(release(1), null);
      expect(store.all.single.anime.id, 2);
      store.toggleFavorite(release(2));
      store.setStatus(release(2), null);
      expect(store.all, isEmpty);
      expect(store.countFavorites(), 0);
      for (final status in CollectionStatus.values) {
        expect(store.byStatus(status), isEmpty);
        expect(store.countStatus(status), 0);
      }
    },
  );

  test(
    'metadata sync refreshes collection snapshots without changing recency',
    () async {
      final store = LibraryStore(await SharedPreferences.getInstance());
      addTearDown(store.dispose);
      store.setStatus(release(1), CollectionStatus.watching);
      final previous = store.byStatus(CollectionStatus.watching);
      final updatedAt = previous.single.updatedAt;

      store.syncSnapshot(release(1, name: 'новое название'));

      expect(store.all.single.anime.displayTitle, 'новое название');
      expect(
        store.byStatus(CollectionStatus.watching).single.anime.displayTitle,
        'новое название',
      );
      expect(store.all.single.updatedAt, updatedAt);
      expect(previous.single.anime.displayTitle, 'тестовое аниме');
    },
  );

  for (final replace in [false, true]) {
    test(
      'backup import refreshes cached collections, replace=$replace',
      () async {
        final store = LibraryStore(await SharedPreferences.getInstance());
        addTearDown(store.dispose);
        store.setStatus(release(1), CollectionStatus.watching);
        store.toggleFavorite(release(1));
        final previous = store.all;
        expect(store.countFavorites(), 1);

        await store.importBackup(
          LibraryImportSnapshot(
            entries: {
              2: LibraryEntry(
                anime: release(2),
                status: CollectionStatus.planned,
                favorite: false,
                updatedAt: DateTime.utc(2026, 1, 1),
              ),
            },
            progress: const {},
          ),
          replace: replace,
        );

        expect(
          store.all.map((entry) => entry.anime.id),
          replace ? [2] : [1, 2],
        );
        expect(store.countFavorites(), replace ? 0 : 1);
        expect(store.countStatus(CollectionStatus.watching), replace ? 0 : 1);
        expect(store.byStatus(CollectionStatus.planned).single.anime.id, 2);
        expect(previous.single.anime.id, 1);
      },
    );
  }

  test(
    'failed backup persistence rolls back browser files and memory',
    () async {
      final persistence = _FailingPreferencesStore();
      SharedPreferencesStorePlatform.instance = persistence;
      SharedPreferences.resetStatic();
      final prefs = await SharedPreferences.getInstance();
      final store = await openLibrary(prefs);
      addTearDown(store.dispose);
      persistence.failNextKey = 'flutter.anishka.files.library/watching.json';
      final snapshot = LibraryImportSnapshot(
        entries: {
          8: LibraryEntry(
            anime: release(8),
            status: CollectionStatus.watching,
            favorite: false,
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        },
        progress: {
          8: WatchProgress(
            episode: 2,
            voice: 'anilibria',
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        },
      );

      await expectLater(
        store.importBackup(snapshot, replace: true),
        throwsA(isA<StateError>()),
      );

      expect(store.all, isEmpty);
      expect(store.progressFor(8), isNull);
      SharedPreferences.resetStatic();
      final reloaded = await SharedPreferences.getInstance();
      final files = BrowserAppDataFiles(reloaded);
      expect(await files.read('library/watching.json'), '[]');
      expect(await files.read('library/anime/8.json'), isNull);
    },
  );

  test(
    'library callbacks cannot mutate state during a backup import',
    () async {
      final persistence = _FailingPreferencesStore();
      SharedPreferencesStorePlatform.instance = persistence;
      SharedPreferences.resetStatic();
      final prefs = await SharedPreferences.getInstance();
      final store = await openLibrary(prefs);
      addTearDown(store.dispose);
      final entered = Completer<void>();
      final releaseWrite = Completer<void>();
      persistence
        ..holdKey = 'flutter.anishka.files.library/anime/8.json'
        ..holdEntered = entered
        ..releaseHold = releaseWrite;
      final importing = store.importBackup(
        LibraryImportSnapshot(
          entries: {
            8: LibraryEntry(
              anime: release(8),
              status: CollectionStatus.watching,
              favorite: false,
              updatedAt: DateTime.utc(2026, 1, 1),
            ),
          },
          progress: const {},
        ),
        replace: true,
      );
      await entered.future;

      store
        ..setStatus(release(9), CollectionStatus.planned)
        ..saveProgress(releaseId: 9, episode: 1, voice: 'anilibria');
      expect(store.entryFor(9), isNull);
      expect(store.progressFor(9), isNull);

      releaseWrite.complete();
      await importing;
      expect(store.entryFor(8), isNotNull);
      expect(store.entryFor(9), isNull);
    },
  );
}

class _FailingPreferencesStore extends InMemorySharedPreferencesStore {
  _FailingPreferencesStore() : super.empty();

  String? failNextKey;
  String? holdKey;
  Completer<void>? holdEntered;
  Completer<void>? releaseHold;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == holdKey) {
      holdKey = null;
      holdEntered?.complete();
      await releaseHold!.future;
    }
    if (key == failNextKey) {
      failNextKey = null;
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}
