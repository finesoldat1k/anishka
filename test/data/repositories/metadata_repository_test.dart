import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_relation.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canonical = UnifiedMetadata(
    id: 42,
    shikimoriId: 42,
    title: 'Test Anime',
  );
  const fallback = UnifiedMetadata(
    id: 777,
    shikimoriId: 0,
    title: 'Test Anime',
  );

  test('canonical lookup depends on the metadata contract', () async {
    final provider = _Metadata('shikimori', details: canonical);
    final repository = _repository([provider]);

    final details = await repository.getShikimoriDetails(42);

    expect(details.id, 42);
    expect(details.displayTitle, canonical.title);
    expect(provider.detailIds, [42]);
  });

  test('details results cannot mutate cached provider collections', () async {
    final genres = ['action'];
    final studios = ['studio'];
    final screenshots = ['still.jpg'];
    final provider = _Metadata(
      'shikimori',
      details: canonical.copyWith(
        genres: genres,
        studios: studios,
        screenshots: screenshots,
      ),
    );
    final repository = _repository([provider]);

    final details = await repository.getShikimoriDetails(42);
    genres.add('comedy');
    studios.add('another studio');
    screenshots.add('late.jpg');

    expect(details.metadataGenres, ['action']);
    expect(details.metadataStudios, ['studio']);
    expect(details.screenshots, ['still.jpg']);
    expect(() => details.metadataGenres.add('drama'), throwsUnsupportedError);
    expect(
      () => details.metadataStudios.add('another'),
      throwsUnsupportedError,
    );
    expect(() => details.screenshots.add('late'), throwsUnsupportedError);

    final cached = await repository.getShikimoriDetails(42);
    expect(cached.metadataGenres, ['action']);
    expect(cached.metadataStudios, ['studio']);
    expect(cached.screenshots, ['still.jpg']);
  });

  test(
    'fallback details keep the route ID instead of the provider ID',
    () async {
      final provider = _Metadata('fallback', results: [fallback]);
      final repository = _repository([provider]);

      final first = await repository.getShikimoriDetails(
        42,
        titleHint: 'Test Anime',
      );
      final cached = await repository.getShikimoriDetails(
        42,
        titleHint: 'Test Anime',
      );

      expect(first.id, 42);
      expect(cached.id, 42);
      expect(provider.queries, ['Test Anime']);
    },
  );

  test('disabled canonical providers do not load details', () async {
    final disabled = _Metadata('shikimori', details: canonical);
    final enabled = _Metadata('fallback', results: [fallback]);
    final repository = _repository(
      [disabled, enabled],
      enabledIds: {'fallback'},
    );

    final details = await repository.getBaseDetails(
      42,
      titleHint: 'Test Anime',
    );

    expect(details?.shikimoriId, 42);
    expect(disabled.detailIds, isEmpty);
    expect(enabled.queries, ['Test Anime']);
  });

  test('disabled canonical providers do not load franchise data', () async {
    final disabled = _Metadata('shikimori', results: [canonical]);
    final enabled = _Metadata('fallback');
    final repository = _repository(
      [disabled, enabled],
      enabledIds: {'fallback'},
    );

    expect(await repository.getRelatedByFranchise('test'), isEmpty);
    expect(disabled.franchises, isEmpty);
  });

  test(
    'a canonical provider outage falls back after bounded retries',
    () async {
      final primary = _Metadata(
        'shikimori',
        error: const ApiException('offline', statusCode: 503),
      );
      final secondary = _Metadata('fallback', results: [fallback]);
      final repository = _repository([primary, secondary]);

      final details = await repository.getShikimoriDetails(
        42,
        titleHint: 'Test Anime',
      );

      expect(details.id, 42);
      expect(primary.detailIds, [42, 42]);
      expect(secondary.queries, ['Test Anime']);
    },
  );

  test(
    'old persistent fallback entries keep canonical identity and refresh',
    () async {
      SharedPreferences.setMockInitialValues({});
      final disk = PersistentCache(await SharedPreferences.getInstance());
      await disk.writeRaw(
        CacheKeys.fallbackDetails(42),
        jsonEncode(fallback.toJson()),
        const Duration(minutes: 30),
      );
      final cache = UnifiedCache()..usePersistent(disk);
      final provider = _Metadata('fallback', results: [fallback]);
      final repository = _repository([provider], cache: cache);

      final cached = await repository.getShikimoriDetails(
        42,
        titleHint: 'Test Anime',
      );
      expect(cached.id, 42);
      expect(provider.queries, isEmpty);

      final fresh = await repository.getShikimoriDetails(
        42,
        titleHint: 'Test Anime',
        refresh: true,
      );
      expect(fresh.id, 42);
      expect(provider.queries, ['Test Anime']);
      final stored = disk.read(
        CacheKeys.fallbackDetails(42),
        (json) => UnifiedMetadata.fromJson(json as Map<String, dynamic>),
      );
      expect(stored?.shikimoriId, 42);
    },
  );

  test('persistent metadata decodes immutable collection snapshots', () async {
    SharedPreferences.setMockInitialValues({});
    final disk = PersistentCache(await SharedPreferences.getInstance());
    final stored = canonical.copyWith(
      genres: ['action'],
      studios: ['studio'],
      screenshots: ['still.jpg'],
    );
    await disk.writeRaw(
      CacheKeys.animeMetadata(42),
      jsonEncode(stored.toJson()),
      const Duration(minutes: 30),
    );
    final cache = UnifiedCache()..usePersistent(disk);
    final repository = _repository([], cache: cache);

    final metadata = await repository.getEnrichedMetadata(42);

    expect(metadata.genres, ['action']);
    expect(metadata.studios, ['studio']);
    expect(metadata.screenshots, ['still.jpg']);
    expect(() => metadata.genres.add('drama'), throwsUnsupportedError);
    expect(() => metadata.studios.add('another'), throwsUnsupportedError);
    expect(() => metadata.screenshots.add('late'), throwsUnsupportedError);
  });

  test(
    'optional poster errors do not discard successful provider responses',
    () async {
      final provider = _Metadata(
        'shikimori',
        details: canonical,
        results: [canonical],
      );
      final repository = _repository([
        provider,
      ], posterFallback: _UnavailablePosters());

      expect((await repository.getShikimoriDetails(42)).id, 42);
      expect(
        (await repository.search(query: 'Test Anime')).single.shikimoriId,
        42,
      );
      expect((await repository.getPopular()).single.id, 42);
    },
  );

  test(
    'enrichment and screenshots load in parallel, share cache and refresh',
    () async {
      final gate = Completer<void>();
      final provider = _Metadata(
        'yani',
        details: fallback.copyWith(description: 'Enriched description'),
      )..detailGate = gate.future;
      final repository = _repository([provider]);
      final loading = repository.getEnrichedMetadata(42, base: canonical);
      await pumpEventQueue();
      expect(provider.detailIds, [42]);
      expect(provider.screenshotIds, [42]);
      gate.complete();

      final enriched = await loading;
      expect(enriched.shikimoriId, 42);
      expect(enriched.title, canonical.title);
      expect(enriched.description, 'Enriched description');
      expect(
        await repository.getEnrichedMetadata(42, base: canonical),
        same(enriched),
      );
      expect(provider.detailIds, [42]);

      await repository.getEnrichedMetadata(42, base: canonical, refresh: true);
      expect(provider.detailIds, [42, 42]);
      expect(provider.screenshotIds, [42, 42]);
    },
  );

  test(
    'refreshing enriched metadata reloads base details and screenshots',
    () async {
      final provider = _Metadata('shikimori', details: canonical)
        ..screenshots = ['old.jpg'];
      final repository = _repository([provider]);
      final original = await repository.getEnrichedMetadata(42);
      expect(original.screenshots, ['old.jpg']);
      provider.details = canonical.copyWith(title: 'Updated Anime');
      provider.screenshots = ['fresh.jpg'];

      expect(await repository.getEnrichedMetadata(42), same(original));
      final refreshed = await repository.getEnrichedMetadata(42, refresh: true);

      expect(refreshed.title, 'Updated Anime');
      expect(refreshed.screenshots, ['fresh.jpg']);
      expect(provider.detailIds, [42, 42]);
      expect(provider.screenshotIds, [42, 42]);
    },
  );

  test('refreshing a page also refreshes related franchise entries', () async {
    final provider = _Metadata(
      'shikimori',
      details: canonical.copyWith(franchise: 'test'),
      results: const [
        UnifiedMetadata(id: 1, shikimoriId: 1, title: 'Old related'),
      ],
    );
    final repository = _repository([provider]);
    final original = await repository.getAnimeWithSources(42);
    expect(original.related.single.displayTitle, 'Old related');
    provider.results = const [
      UnifiedMetadata(id: 2, shikimoriId: 2, title: 'Fresh related'),
    ];

    expect(await repository.getAnimeWithSources(42), same(original));
    final refreshed = await repository.getAnimeWithSources(42, refresh: true);

    expect(refreshed.related.single.id, 2);
    expect(refreshed.related.single.displayTitle, 'Fresh related');
    expect(provider.franchises, ['test', 'test']);
  });

  test(
    'related releases merge direct links with same-kind franchise entries',
    () async {
      const direct = UnifiedMetadata(
        id: 43,
        shikimoriId: 43,
        title: 'Direct prequel',
        kind: 'tv',
      );
      const franchiseOnly = UnifiedMetadata(
        id: 44,
        shikimoriId: 44,
        title: 'Earlier season',
        kind: 'tv',
      );
      const otherFormat = UnifiedMetadata(
        id: 45,
        shikimoriId: 45,
        title: 'Short spin-off',
        kind: 'ona',
      );
      final provider = _RelatedMetadata(
        id: 'shikimori',
        details: canonical.copyWith(franchise: 'test', kind: 'tv'),
        directRelated: const [
          RelatedAnimeMetadata(
            anime: direct,
            relationType: AnimeRelationType.prequel,
          ),
        ],
        franchiseResults: const [
          direct,
          franchiseOnly,
          otherFormat,
          canonical,
          UnifiedMetadata(id: 46, shikimoriId: 46, title: ''),
        ],
      );
      final repository = _repository([provider]);

      final result = await repository.getAnimeWithSources(42);

      expect(result.related.map((anime) => anime.id).toSet(), {43, 44});
      final directResult = result.related.singleWhere(
        (anime) => anime.id == 43,
      );
      final franchiseResult = result.related.singleWhere(
        (anime) => anime.id == 44,
      );
      expect(directResult.relationType, AnimeRelationType.prequel);
      expect(franchiseResult.relationType, AnimeRelationType.franchise);
      expect(provider.franchises, ['test']);
    },
  );

  test('cached anime source results cannot be changed by callers', () async {
    final metadata = _Metadata(
      'shikimori',
      details: canonical.copyWith(genres: ['action'], studios: ['studio']),
    );
    final sourceProvider = _SourceProvider();
    final repository = _repository(
      [metadata],
      sourceProviders: [sourceProvider],
    );

    final result = await repository.getAnimeWithSources(42);

    expect(result.sources, hasLength(1));
    expect(() => result.sources.clear(), throwsUnsupportedError);
    expect(
      () => result.sources.single.release.episodes.clear(),
      throwsUnsupportedError,
    );
    expect(
      () => result.sources.single.release.genres.clear(),
      throwsUnsupportedError,
    );
    expect(() => result.shikimoriAnime.genres!.clear(), throwsUnsupportedError);
    expect(
      () => result.shikimoriAnime.studios!.clear(),
      throwsUnsupportedError,
    );

    final cached = await repository.getAnimeWithSources(42);
    expect(cached.sources, hasLength(1));
    expect(cached.sources.single.release.episodes, hasLength(1));
    expect(cached.sources.single.release.genres, ['action']);
  });
}

UnifiedRepository _repository(
  List<MetadataProvider> providers, {
  Set<String>? enabledIds,
  UnifiedCache? cache,
  PosterProvider? posterFallback,
  List<SourceProvider> sourceProviders = const [],
}) => UnifiedRepository(
  registry: ApiServiceRegistry(
    metadata: MetadataProviderRegistry.create(
      providers: providers,
      enabledIds:
          enabledIds ?? providers.map((provider) => provider.id).toSet(),
    ),
    sources: SourceProviderRegistry.create(
      providers: sourceProviders,
      enabledIds: sourceProviders.map((provider) => provider.id).toSet(),
    ),
  ),
  cache: cache ?? UnifiedCache(),
  posterFallback: posterFallback,
);

class _Metadata implements MetadataProvider {
  _Metadata(this.id, {this.details, this.results = const [], this.error});

  @override
  final String id;
  @override
  String get displayName => id;

  UnifiedMetadata? details;
  List<UnifiedMetadata> results;
  List<String> screenshots = const [];
  final Exception? error;
  Future<void>? detailGate;
  final detailIds = <int>[];
  final queries = <String>[];
  final franchises = <String>[];
  final screenshotIds = <int>[];

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async {
    detailIds.add(shikimoriId);
    if (error != null) throw error!;
    await detailGate;
    return details;
  }

  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) async {
    queries.add(query);
    return results;
  }

  @override
  Future<List<String>> getScreenshots(int shikimoriId) async {
    screenshotIds.add(shikimoriId);
    return screenshots;
  }

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async {
    franchises.add(franchise);
    return results;
  }
}

class _RelatedMetadata extends _Metadata implements RelatedMetadataProvider {
  _RelatedMetadata({
    required String id,
    required UnifiedMetadata? details,
    required this.directRelated,
    required this.franchiseResults,
  }) : super(id, details: details);

  final List<RelatedAnimeMetadata> directRelated;
  final List<UnifiedMetadata> franchiseResults;

  @override
  Future<List<RelatedAnimeMetadata>> getRelatedByAnimeId(
    int shikimoriId, {
    int limit = 30,
  }) async => directRelated.take(limit).toList();

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async {
    franchises.add(franchise);
    return franchiseResults.take(limit).toList();
  }
}

class _SourceProvider implements SourceProvider {
  final _source = UnifiedSource(
    id: 'source-1',
    providerId: 'test',
    title: 'Test Studio',
    episodes: const [
      UnifiedEpisode(
        id: 'episode-1',
        ordinal: 1,
        title: 'Episode 1',
        hls720: 'https://video.example/episode.m3u8',
      ),
    ],
  );

  @override
  String get id => 'test';

  @override
  String get displayName => 'Test';

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => [_source];

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => _source;

  @override
  Future<List<UnifiedSource>> search(String query) async => [_source];
}

class _UnavailablePosters implements PosterProvider {
  @override
  Future<Map<int, String>> postersForIds(Iterable<int> ids) async =>
      throw StateError('posters offline');
}
