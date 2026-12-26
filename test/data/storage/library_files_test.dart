import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/details/view_models/details_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

class _Files extends NativeAppDataFiles {
  _Files(super.directory);

  final writes = <String>[];
  String? fail;
  Completer<void>? hold;
  final entered = Completer<void>();

  @override
  Future<void> writeAtomic(String name, String contents) async {
    writes.add(name);
    if (name == fail) throw const FileSystemException('disk full');
    if (hold case final gate?) {
      hold = null;
      entered.complete();
      await gate.future;
    }
    await super.writeAtomic(name, contents);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late _Files files;
  final anime = AnimeRelease.fromSnapshot({
    'shikimori_id': 59088,
    'id': 42,
    'name': 'Токийские мстители',
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final directory = await Directory.systemTemp.createTemp('anishka-library-');
    addTearDown(() => directory.delete(recursive: true));
    files = _Files(directory.path);
  });

  Future<LibraryStore> open() async {
    final store = await LibraryStore.open(prefs, files: files);
    addTearDown(store.dispose);
    return store;
  }

  Future<Object?> read(String path) async =>
      jsonDecode((await files.read('library/$path.json'))!);

  test('opening details creates a visit even before metadata, with no progress or lists', () async {
    final store = await open();
    expect(await files.listLibraryAnime(), isEmpty);
    final history = SearchStore(prefs);
    addTearDown(history.dispose);
    final model = DetailsViewModel(
      repository: FakeAnimeRepository(),
      library: store,
      history: history,
      animeId: 59088,
    );
    model.dispose();
    await store.flush();
    expect(await files.listLibraryAnime(), ['59088.json']);
    final record = await read('anime/59088') as Map;
    expect(record['shikimori_id'], 59088);
    expect(record['episode'], isNull);
    expect(record['watched_episodes'], isEmpty);
    expect(record['position_seconds'], 0);
    for (final name in ['favorites', 'watching', 'completed', 'planned']) {
      expect(await read(name), []);
    }
    final reloaded = await open();
    expect(reloaded.all, isEmpty);
    expect(reloaded.progressFor(59088), isNull);
    expect(reloaded.toBackupJson()['progress'], isEmpty);
    files.writes.clear();
    reloaded.recordOpened(59088);
    await reloaded.flush();
    expect(files.writes, isEmpty);
  });

  test(
    'switching after a restart marks only the episode left, even at zero',
    () async {
      final store = await open();
      store.saveProgress(releaseId: 21, episode: 1, voice: 'anilibria');
      await store.flush();

      final resumed = await open();
      resumed
        ..saveProgress(releaseId: 42, episode: 3, voice: 'anilibria')
        ..saveProgress(releaseId: 21, episode: 1, voice: 'kodik');
      expect(resumed.progressFor(21)!.watchedEpisodes, isEmpty);
      resumed.saveProgress(releaseId: 21, episode: 2, voice: 'kodik');
      await resumed.flush();
      final record = await read('anime/21') as Map;
      expect(record['watched_episodes'], [1]);
      expect(record['episode'], 2);

      resumed
        ..saveProgress(
          releaseId: 21,
          episode: 5,
          voice: 'yani',
          positionSeconds: .897,
        )
        ..saveProgress(releaseId: 21, episode: 1, voice: 'anilibria');
      await resumed.flush();
      final reloaded = await open();
      final progress = reloaded.progressFor(21)!;
      expect(progress.watchedEpisodes, {1, 2, 5});
      expect(
        progress.continuationIn(
          animeDetails(21, playable: true).sources.single.episodes,
        ),
        1,
      );
      expect(reloaded.progressFor(42)!.watchedEpisodes, isEmpty);
    },
  );

  test(
    'only Shikimori IDs enter lists; clearing all labels keeps playback',
    () async {
      final store = await open();
      store
        ..setStatus(anime, CollectionStatus.planned)
        ..toggleFavorite(anime)
        ..saveProgress(
          releaseId: 59088,
          episode: 9,
          voice: 'yani:a',
          watched: true,
        );
      await store.flush();
      expect(await read('planned'), [59088]);
      expect(await read('favorites'), [59088]);
      store.setStatus(anime, CollectionStatus.watching);
      await store.flush();
      expect(await read('planned'), []);
      expect(await read('watching'), [59088]);
      store.setStatus(anime, CollectionStatus.completed);
      await store.flush();
      expect(await read('watching'), []);
      expect(await read('completed'), [59088]);
      final saved = await open();
      expect(saved.entryFor(59088)!.anime.name, anime.name);
      expect(saved.entryFor(59088)!.anime.id, 42);
      expect(saved.statusOf(59088), CollectionStatus.completed);
      expect(saved.isFavorite(59088), isTrue);
      saved
        ..toggleFavorite(anime)
        ..setStatus(anime, null)
        ..saveProgress(
          releaseId: 59088,
          episode: 11,
          voice: 'kodik:b',
          positionSeconds: 236.75,
        );
      await saved.flush();
      expect(await files.listLibraryAnime(), ['59088.json']);
      expect(await read('favorites'), []);
      expect(await read('completed'), []);
      final restored = await open();
      restored.recordOpened(59088);
      expect(restored.all, isEmpty);
      final progress = restored.progressFor(59088)!;
      expect(progress.watchedEpisodes, {9});
      expect(progress.episode, 11);
      expect(progress.voice, 'kodik:b');
      expect(progress.positionSeconds, 236.75);
      expect(prefs.get('anishka.library.v1'), isNull);
      expect(prefs.get('anishka.progress.v1'), isNull);
    },
  );

  test('partial migration retries from preferences and also restores unlisted titles', () async {
    final history = SearchStore(prefs)..addVisited(animeCard(123));
    history.dispose();
    final entry = LibraryEntry(
      anime: anime,
      status: CollectionStatus.watching,
      favorite: true,
      updatedAt: DateTime(2025),
    );
    await prefs.setString('anishka.library.v1', jsonEncode([entry.toJson()]));
    await prefs.setString(
      'anishka.progress.v1',
      jsonEncode({
        '-59088': {
          'episode': 2,
          'voice': 'a',
          'watched_episodes': [2],
          'updated_at': '2025-01-01',
        },
        '42': {
          'episode': 1,
          'voice': 'provider',
          'watched_episodes': [1],
          'updated_at': '2024-12-31',
        },
        '59088': {
          'episode': 5,
          'voice': 'b',
          'position_seconds': 1.25,
          'updated_at': '2025-01-02',
        },
        '81': {'episode': 7, 'voice': 'c', 'updated_at': '2025-01-02'},
      }),
    );
    files.fail = 'library/anime/81.json';
    final failed = await open();
    expect(failed.storageError, isNotNull);
    expect(failed.lastEpisodeFor(81), 7);
    expect(prefs.containsKey('anishka.library.v1'), isTrue);
    expect(prefs.containsKey('anishka.progress.v1'), isTrue);
    files.fail = null;
    final migrated = await open();
    expect(migrated.storageError, isNull);
    expect(
      await files.listLibraryAnime(),
      unorderedEquals(['59088.json', '81.json', '123.json']),
    );
    expect(prefs.containsKey('anishka.library.v1'), isFalse);
    expect(prefs.containsKey('anishka.progress.v1'), isFalse);
    expect(await read('favorites'), [59088]);
    expect(await read('watching'), [59088]);
    final restored = await open();
    expect(restored.all, hasLength(1));
    expect(restored.progressFor(59088)!.watchedEpisodes, {1, 2});
    expect(restored.progressFor(59088)!.positionSeconds, 1.25);
    expect(restored.lastEpisodeFor(81), 7);
    expect(restored.progressFor(123), isNull);
  });

  test('a slow checkpoint cannot overwrite newer playback or touch unrelated files', () async {
    final store = await open();
    store.setStatus(anime, CollectionStatus.watching);
    await store.flush();
    files.writes.clear();
    final gate = files.hold = Completer<void>();
    store.saveProgress(releaseId: 59088, episode: 8, voice: 'a');
    await files.entered.future;
    store
      ..saveProgress(releaseId: 59088, episode: 8, voice: 'a', watched: true)
      ..saveProgress(
        releaseId: 59088,
        episode: 9,
        voice: 'b',
        positionSeconds: 4.5,
      );
    gate.complete();
    await store.flush();
    expect(files.writes.toSet(), {'library/anime/59088.json'});
    final record = await read('anime/59088') as Map;
    expect(record['episode'], 9);
    expect(record['watched_episodes'], [8]);
    expect(record['voice'], 'b');
    expect(record['position_seconds'], 4.5);
  });

  test('damaged files do not hide or overwrite unrelated records', () async {
    final store = await open();
    store
      ..toggleFavorite(anime)
      ..saveProgress(releaseId: 33, episode: 2, voice: 'second');
    await store.flush();
    await files.writeAtomic('library/anime/59088.json', '{broken');
    await files.writeAtomic('library/planned.json', '[broken');
    final restored = await open();
    expect(restored.storageError, isNotNull);
    expect(restored.isFavorite(59088), isTrue);
    expect(restored.lastEpisodeFor(33), 2);
    restored.recordOpened(59088);
    restored.setStatus(
      AnimeRelease.fromSnapshot({'id': 33}),
      CollectionStatus.watching,
    );
    await restored.flush();
    expect(await files.read('library/anime/59088.json'), '{broken');
    expect(await files.read('library/planned.json'), '[broken');
    expect(await read('watching'), [33]);
  });

  test(
    'backup replacement clears omitted progress even across a restart',
    () async {
      final store = await open();
      store
        ..toggleFavorite(anime)
        ..saveProgress(releaseId: 59088, episode: 5, voice: 'first')
        ..saveProgress(releaseId: 33, episode: 2, voice: 'second');
      await store.importBackup(
        LibraryImportSnapshot(
          entries: const {},
          progress: {
            81: WatchProgress(
              episode: 9,
              voice: 'new',
              updatedAt: DateTime(2026),
            ),
          },
        ),
        replace: true,
      );
      final restored = await open();
      expect(restored.all, isEmpty);
      expect(restored.progressFor(33), isNull);
      expect(restored.progressFor(59088), isNull);
      expect(restored.lastEpisodeFor(81), 9);
      expect((await read('anime/59088') as Map)['episode'], isNull);
    },
  );
}
