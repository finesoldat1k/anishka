import 'dart:async';

import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UnifiedRepository detail flow', () {
    late _MockMetadata provider;
    late UnifiedRepository repository;
    late UnifiedCache cache;

    setUp(() {
      provider = _MockMetadata(
        'yani',
        const UnifiedMetadata(
          id: 777,
          shikimoriId: 0,
          title: 'Test Anime',
          englishTitle: 'Test Anime',
          description: 'description',
          year: 2024,
          genres: ['action'],
        ),
      );
      cache = UnifiedCache();
      repository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [provider],
            enabledIds: {'yani'},
          ),
          sources: SourceProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
        ),
        cache: cache,
      );
    });

    test('uses the canonical route id and emits a partial result', () async {
      final partials = <AnimeWithSources>[];

      final full = await repository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
        onPartial: partials.add,
      );

      expect(full.shikimoriAnime.id, 42);
      expect(full.displayTitle, 'Test Anime');
      expect(full.shikimoriAnime.metadataYear, 2024);
      expect(full.sources, isEmpty);
      expect(partials, hasLength(1));
      expect(partials.single.shikimoriAnime.id, 42);
      expect(partials.single.sources, isEmpty);
    });

    test('serves repeated loads from cache and refreshes on demand', () async {
      await repository.getAnimeWithSources(42, titleHint: 'Test Anime');
      expect(provider.searchCalls, 1);
      expect(provider.detailsCalls, 1);
      expect(provider.screenshotCalls, 1);

      await repository.getAnimeWithSources(42, titleHint: 'Test Anime');
      expect(provider.searchCalls, 1);
      expect(provider.detailsCalls, 1);
      expect(provider.screenshotCalls, 1);

      await repository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
        refresh: true,
      );
      expect(provider.searchCalls, 2);
      expect(provider.detailsCalls, 2);
      expect(provider.screenshotCalls, 2);
    });

    test('clearing the cache blocks a late complete page write', () async {
      final gate = Completer<void>();
      provider.screenshotGate = gate.future;
      final partials = <AnimeWithSources>[];
      final pending = repository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
        onPartial: partials.add,
      );
      await pumpEventQueue();
      expect(partials, hasLength(1));
      expect(provider.screenshotCalls, 1);

      cache.clear();
      gate.complete();

      expect((await pending).shikimoriAnime.id, 42);
      expect(repository.cachedAnimeWithSources(42), isNull);
    });

    test(
      'invalidating a page before base metadata arrives blocks its write',
      () async {
        final gate = Completer<void>();
        provider.searchGate = gate.future;
        final pending = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
        );
        await pumpEventQueue();
        expect(provider.searchCalls, 1);

        cache.invalidate(CacheKeys.animeWithSources(42));
        gate.complete();

        expect((await pending).shikimoriAnime.id, 42);
        expect(repository.cachedAnimeWithSources(42), isNull);
      },
    );

    test(
      'an old page cannot overwrite a fresh load after clearing the cache',
      () async {
        final gate = Completer<void>();
        provider.screenshotGate = gate.future;
        final pending = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
        );
        await pumpEventQueue();
        expect(provider.screenshotCalls, 1);

        cache.clear();
        provider
          ..metadata = provider.metadata.copyWith(title: 'Updated Anime')
          ..screenshotGate = null;
        final fresh = await repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          refresh: true,
        );
        expect(fresh.displayTitle, 'Updated Anime');

        gate.complete();
        expect((await pending).displayTitle, 'Test Anime');
        expect(repository.cachedAnimeWithSources(42), same(fresh));
      },
    );

    for (final refresh in [false, true]) {
      test('shares complete loads and partials, refresh=$refresh', () async {
        final gate = Completer<void>();
        provider.screenshotGate = gate.future;
        final firstPartials = <AnimeWithSources>[];
        final secondPartials = <AnimeWithSources>[];
        final latePartials = <AnimeWithSources>[];
        final first = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          refresh: refresh,
          onPartial: firstPartials.add,
        );
        final second = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          refresh: refresh,
          onPartial: secondPartials.add,
        );
        await pumpEventQueue();
        expect(firstPartials, hasLength(1));
        expect(secondPartials, hasLength(1));

        final late = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          refresh: refresh,
          onPartial: latePartials.add,
        );
        await pumpEventQueue();
        expect(latePartials, hasLength(1));
        expect(provider.searchCalls, 1);

        gate.complete();
        final results = await Future.wait([first, second, late]);
        expect(results[1], same(results.first));
        expect(results[2], same(results.first));
        expect(provider.detailsCalls, 1);
        expect(provider.screenshotCalls, 1);

        final cachedPartials = <AnimeWithSources>[];
        expect(
          await repository.getAnimeWithSources(
            42,
            onPartial: cachedPartials.add,
          ),
          same(results.first),
        );
        expect(cachedPartials, isEmpty);
      });
    }

    test(
      'a failed shared load settles every subscriber and allows retry',
      () async {
        final gate = Completer<void>();
        provider
          ..searchGate = gate.future
          ..error = const FormatException('invalid metadata');
        final firstPartials = <AnimeWithSources>[];
        final secondPartials = <AnimeWithSources>[];
        final first = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          onPartial: firstPartials.add,
        );
        final second = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          onPartial: secondPartials.add,
        );
        final failures = Future.wait([
          expectLater(first, throwsException),
          expectLater(second, throwsException),
        ]);
        await pumpEventQueue();
        expect(provider.searchCalls, 1);

        gate.complete();
        await failures;
        expect(firstPartials, isEmpty);
        expect(secondPartials, isEmpty);
        expect(repository.cachedAnimeWithSources(42), isNull);

        provider
          ..error = null
          ..searchGate = null;
        final recoveredPartials = <AnimeWithSources>[];
        final recovered = await repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          onPartial: recoveredPartials.add,
        );
        expect(recovered.displayTitle, 'Test Anime');
        expect(recoveredPartials, hasLength(1));
        expect(provider.searchCalls, 2);
        expect(repository.cachedAnimeWithSources(42), same(recovered));
      },
    );

    test(
      'a failed refresh preserves the complete page and allows retry',
      () async {
        final original = await repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
        );
        provider.error = const FormatException('invalid metadata');

        await expectLater(
          repository.getAnimeWithSources(
            42,
            titleHint: 'Test Anime',
            refresh: true,
          ),
          throwsException,
        );
        expect(repository.cachedAnimeWithSources(42), same(original));

        provider
          ..error = null
          ..metadata = provider.metadata.copyWith(title: 'Updated Anime');
        final partials = <AnimeWithSources>[];
        final refreshed = await repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          refresh: true,
          onPartial: partials.add,
        );
        expect(partials.single.displayTitle, 'Updated Anime');
        expect(refreshed.displayTitle, 'Updated Anime');
        expect(repository.cachedAnimeWithSources(42), same(refreshed));
      },
    );

    test(
      'a preview callback error does not break another subscriber',
      () async {
        final gate = Completer<void>();
        provider.screenshotGate = gate.future;
        final error = StateError('preview failed');
        final failed = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          onPartial: (_) => throw error,
        );
        final failure = expectLater(failed, throwsA(same(error)));
        final partials = <AnimeWithSources>[];
        final pending = repository.getAnimeWithSources(
          42,
          titleHint: 'Test Anime',
          onPartial: partials.add,
        );
        await pumpEventQueue();
        expect(partials, hasLength(1));

        gate.complete();
        final result = await pending;
        await failure;
        expect(result.displayTitle, 'Test Anime');
        expect(repository.cachedAnimeWithSources(42), same(result));
        expect(provider.searchCalls, 1);
      },
    );

    test('an invalidated load cannot remove the current preview', () async {
      final oldGate = Completer<void>();
      provider.screenshotGate = oldGate.future;
      final old = repository.getAnimeWithSources(42, titleHint: 'Test Anime');
      await pumpEventQueue();
      expect(provider.screenshotCalls, 1);

      cache.clear();
      final newGate = Completer<void>();
      provider
        ..metadata = provider.metadata.copyWith(title: 'Updated Anime')
        ..screenshotGate = newGate.future;
      final current = repository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
      );
      await pumpEventQueue();
      expect(provider.screenshotCalls, 2);

      oldGate.complete();
      expect((await old).displayTitle, 'Test Anime');
      final partials = <AnimeWithSources>[];
      final late = repository.getAnimeWithSources(42, onPartial: partials.add);
      await pumpEventQueue();
      expect(partials.single.displayTitle, 'Updated Anime');

      newGate.complete();
      final result = await current;
      expect(await late, same(result));
      expect(result.displayTitle, 'Updated Anime');
      expect(repository.cachedAnimeWithSources(42), same(result));
    });

    test('expands a lightweight source before dropping it', () async {
      final lazy = _LazySource();
      final lazyRepository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [provider],
            enabledIds: {'yani'},
          ),
          sources: SourceProviderRegistry.create(
            providers: [lazy],
            enabledIds: {'lazy'},
          ),
        ),
        cache: UnifiedCache(),
      );

      final full = await lazyRepository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
      );

      expect(full.sources, hasLength(1));
      expect(full.sources.single.sourceType, 'lazy');
      expect(full.sources.single.episodes, hasLength(2));
      expect(lazy.getSourceCalls, 1);
    });

    test('orders sources by the registry priority', () async {
      final beta = _MockSource('beta');
      final alpha = _MockSource('alpha');
      final sources = SourceProviderRegistry.create(
        providers: [beta, alpha],
        enabledIds: {'beta', 'alpha'},
      );
      // Move alpha in front of beta, as the settings screen would.
      sources.reorder(1, 0);

      final orderedRepository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [provider],
            enabledIds: {'yani'},
          ),
          sources: sources,
        ),
        cache: UnifiedCache(),
      );

      final full = await orderedRepository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
      );

      expect(full.sources.map((source) => source.sourceType), [
        'alpha',
        'beta',
      ]);
    });

    test('old cached anime posters never become studio logos', () async {
      const image = 'https://images.example/anime-frame.jpg';
      final providers = [
        for (final id in ['kodik', 'hdrezka', 'sameband', 'custom'])
          _MockSource(id, logoUrl: image),
      ];
      final logoRepository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [provider],
            enabledIds: {'yani'},
          ),
          sources: SourceProviderRegistry.create(
            providers: providers,
            enabledIds: providers.map((item) => item.id).toSet(),
          ),
        ),
        cache: UnifiedCache(),
      );
      final full = await logoRepository.getAnimeWithSources(
        42,
        titleHint: 'Test Anime',
      );
      expect(full.sources, hasLength(4));
      for (final source in full.sources) {
        expect(
          source.voiceover.logoUrl,
          source.sourceType == 'custom' ? image : null,
        );
      }
    });
  });

  group('UnifiedRepository source discovery', () {
    late _MockSource provider;
    late SourceProviderRegistry sources;
    late UnifiedRepository repository;

    setUp(() {
      provider = _MockSource('alpha');
      sources = SourceProviderRegistry.create(
        providers: [provider],
        enabledIds: {'alpha'},
      );
      repository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
          sources: sources,
        ),
        cache: UnifiedCache(),
      );
    });

    test(
      'shares in-flight lookups, caches results and refreshes on demand',
      () async {
        final gate = Completer<void>();
        provider.lookupGate = gate.future;
        final first = repository.findSourcesByShikimoriId(42);
        final second = repository.findSourcesByShikimoriId(42);
        await pumpEventQueue();
        expect(provider.lookupCalls, 1);
        gate.complete();

        final results = await Future.wait([first, second]);
        expect(identical(results.first, results.last), isTrue);
        expect(
          (await repository.findSourcesByShikimoriId(42)).single.providerId,
          'alpha',
        );
        expect(provider.lookupCalls, 1);

        await repository.findSourcesByShikimoriId(42, refresh: true);
        expect(provider.lookupCalls, 2);
      },
    );

    test(
      'refresh reads the current enabled providers and priority order',
      () async {
        final beta = _MockSource('beta');
        sources = SourceProviderRegistry.create(
          providers: [provider, beta],
          enabledIds: {'alpha', 'beta'},
        );
        final registry = ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: const [],
            enabledIds: const {},
          ),
          sources: sources,
        );
        final repository = UnifiedRepository(
          registry: registry,
          cache: UnifiedCache(),
        );

        expect(
          (await repository.findSourcesByShikimoriId(42))
              .map((source) => source.providerId),
          ['alpha', 'beta'],
        );
        sources.reorder(1, 0);
        expect(
          (await repository.findSourcesByShikimoriId(
            42,
            refresh: true,
          )).map((source) => source.providerId),
          ['beta', 'alpha'],
        );

        registry.reconfigure(
          metadata: registry.metadata,
          sources: SourceProviderRegistry.create(
            providers: [beta],
            enabledIds: {'beta'},
          ),
        );
        expect(
          (await repository.findSourcesByShikimoriId(
            42,
            refresh: true,
          )).single.providerId,
          'beta',
        );
        expect(provider.lookupCalls, 2);
        expect(beta.lookupCalls, 3);
      },
    );
  });

  group('UnifiedRepository source recovery', () {
    late _MockSource source;
    late UnifiedCache cache;
    late UnifiedRepository repository;

    setUp(() {
      source = _MockSource('alpha');
      cache = UnifiedCache();
      repository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [
              _MockMetadata(
                'shikimori',
                const UnifiedMetadata(
                  id: 42,
                  shikimoriId: 42,
                  title: 'Test Anime',
                ),
              ),
            ],
            enabledIds: {'shikimori'},
          ),
          sources: SourceProviderRegistry.create(
            providers: [source],
            enabledIds: {'alpha'},
          ),
        ),
        cache: cache,
      );
    });

    test(
      'a partial result retries only the failed library on the next visit',
      () async {
        final missing = _MockSource('beta')
          ..error = TimeoutException('offline');
        final absent = _MockSource('empty')..empty = true;
        repository = UnifiedRepository(
          registry: ApiServiceRegistry(
            metadata: MetadataProviderRegistry.create(
              providers: [
                _MockMetadata(
                  'shikimori',
                  const UnifiedMetadata(
                    id: 59088,
                    shikimoriId: 59088,
                    title: 'Токийские мстители: Битва трёх небожителей',
                  ),
                ),
              ],
              enabledIds: {'shikimori'},
            ),
            sources: SourceProviderRegistry.create(
              providers: [source, missing, absent],
              enabledIds: {'alpha', 'beta', 'empty'},
            ),
          ),
          cache: cache,
        );
        final slow = Completer<void>();
        missing.lookupGate = slow.future;
        final pending = repository.getAnimeWithSources(59088);
        await pumpEventQueue();
        final ready = await repository
            .sourceProgress(59088)
            .first
            .timeout(const Duration(seconds: 2));
        expect(ready.sources.single.sourceType, 'alpha');
        expect(repository.cachedAnimeWithSources(59088), isNull);
        slow.complete();
        final partial = await pending;
        expect(partial.sources.single.sourceType, 'alpha');
        expect(partial.sourceFailures.single, startsWith('beta:'));
        expect(repository.cachedAnimeWithSources(59088), isNull);
        missing.error = null;
        final complete = await repository.getAnimeWithSources(59088);
        expect(complete.sources.map((source) => source.sourceType), [
          'alpha',
          'beta',
        ]);
        expect(complete.sourceFailures, isEmpty);
        expect(source.lookupCalls, 1);
        expect(absent.lookupCalls, 1);
        expect(missing.lookupCalls, 2);
        expect(repository.cachedAnimeWithSources(59088), same(complete));
      },
    );

    test(
      'failed lookups reach all callers and allow an immediate retry',
      () async {
        final error = StateError('source offline');
        final gate = Completer<void>();
        source
          ..error = error
          ..lookupGate = gate.future;
        final first = repository.findSourcesByShikimoriId(42);
        final second = repository.findSourcesByShikimoriId(42);
        final failures = Future.wait([
          expectLater(first, throwsA(same(error))),
          expectLater(second, throwsA(same(error))),
        ]);
        await pumpEventQueue();
        expect(source.lookupCalls, 1);

        gate.complete();
        await failures;
        expect(cache.hasFresh(CacheKeys.sourcesByShikimori(42)), isFalse);

        source.error = null;
        expect(await repository.findSourcesByShikimoriId(42), hasLength(1));
        expect(source.lookupCalls, 2);
      },
    );

    test(
      'a source outage does not cache a complete page without episodes',
      () async {
        final error = StateError('source offline');
        source.error = error;
        final partials = <AnimeWithSources>[];

        await expectLater(
          repository.getAnimeWithSources(42, onPartial: partials.add),
          throwsA(same(error)),
        );
        expect(partials.single.displayTitle, 'Test Anime');
        expect(repository.cachedAnimeWithSources(42), isNull);
        expect(cache.hasFresh(CacheKeys.sourcesByShikimori(42)), isFalse);

        source.error = null;
        final recovered = await repository.getAnimeWithSources(42);
        expect(recovered.hasEpisodes, isTrue);
        expect(repository.cachedAnimeWithSources(42), same(recovered));
        expect(source.lookupCalls, 2);
      },
    );

    test('a source outage during refresh preserves cached episodes', () async {
      final original = await repository.getAnimeWithSources(42);
      final cachedSources = await repository.findSourcesByShikimoriId(42);
      final error = StateError('source offline');
      source.error = error;

      await expectLater(
        repository.getAnimeWithSources(42, refresh: true),
        throwsA(same(error)),
      );
      expect(repository.cachedAnimeWithSources(42), same(original));
      expect(await repository.getAnimeWithSources(42), same(original));
      expect(
        await repository.findSourcesByShikimoriId(42),
        same(cachedSources),
      );
      expect(original.hasEpisodes, isTrue);

      source.error = null;
      final recovered = await repository.getAnimeWithSources(42, refresh: true);
      expect(recovered.hasEpisodes, isTrue);
      expect(source.lookupCalls, 3);
    });

    test(
      'successful empty results are reused until an explicit refresh',
      () async {
        source.empty = true;

        final empty = await repository.getAnimeWithSources(42);
        expect(empty.hasEpisodes, isFalse);
        expect(await repository.getAnimeWithSources(42), same(empty));
        expect(await repository.findSourcesByShikimoriId(42), isEmpty);
        expect(source.lookupCalls, 1);

        source.empty = false;
        final refreshed = await repository.getAnimeWithSources(
          42,
          refresh: true,
        );
        expect(refreshed.hasEpisodes, isTrue);
        expect(source.lookupCalls, 2);
      },
    );
  });
}

class _MockMetadata implements MetadataProvider {
  _MockMetadata(this.id, this.metadata);

  @override
  final String id;

  UnifiedMetadata metadata;
  Future<void>? searchGate;
  Future<void>? screenshotGate;
  Exception? error;

  int searchCalls = 0;
  int detailsCalls = 0;
  int screenshotCalls = 0;

  @override
  String get displayName => id;

  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) async {
    searchCalls++;
    final result = metadata;
    await searchGate;
    if (error != null) throw error!;
    return [result];
  }

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async {
    detailsCalls++;
    if (error != null) throw error!;
    return metadata;
  }

  @override
  Future<List<String>> getScreenshots(int shikimoriId) async {
    screenshotCalls++;
    await screenshotGate;
    return const [];
  }

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async {
    return const [];
  }
}

class _LazySource implements SourceProvider {
  int getSourceCalls = 0;

  @override
  String get id => 'lazy';

  @override
  String get displayName => 'lazy';

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async {
    return [
      UnifiedSource(
        id: 'lazy:$shikimoriId',
        providerId: id,
        title: 'lazy',
        episodeCount: 0,
      ),
    ];
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    getSourceCalls++;
    return UnifiedSource(
      id: sourceId,
      providerId: id,
      title: 'lazy',
      episodeCount: 2,
      episodes: const [
        UnifiedEpisode(id: 'lazy-1', ordinal: 1, title: '1'),
        UnifiedEpisode(id: 'lazy-2', ordinal: 2, title: '2'),
      ],
    );
  }

  @override
  Future<List<UnifiedSource>> search(String query) async => const [];
}

class _MockSource implements SourceProvider {
  _MockSource(this.id, {this.logoUrl});

  final String? logoUrl;
  int lookupCalls = 0;
  Future<void>? lookupGate;
  Object? error;
  bool empty = false;

  @override
  final String id;

  @override
  String get displayName => id;

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async {
    lookupCalls++;
    await lookupGate;
    if (error != null) throw error!;
    if (empty) return const [];
    return [
      UnifiedSource(
        id: '$id:$shikimoriId',
        providerId: id,
        title: id,
        logoUrl: logoUrl,
        episodeCount: 1,
        hasDirectStreams: true,
        episodes: [
          UnifiedEpisode(
            id: '$id-1',
            ordinal: 1,
            title: '1',
            hls720: 'https://example/$id.m3u8',
          ),
        ],
      ),
    ];
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;

  @override
  Future<List<UnifiedSource>> search(String query) async {
    if (error != null) throw error!;
    return const [];
  }
}
