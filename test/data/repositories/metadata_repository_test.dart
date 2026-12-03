import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart';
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
    },
  );
}

UnifiedRepository _repository(
  List<MetadataProvider> providers, {
  Set<String>? enabledIds,
  UnifiedCache? cache,
  PosterProvider? posterFallback,
}) => UnifiedRepository(
  registry: ApiServiceRegistry(
    metadata: MetadataProviderRegistry.create(
      providers: providers,
      enabledIds:
          enabledIds ?? providers.map((provider) => provider.id).toSet(),
    ),
    sources: SourceProviderRegistry.create(
      providers: const [],
      enabledIds: const {},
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

  final UnifiedMetadata? details;
  final List<UnifiedMetadata> results;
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
    return const [];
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

class _UnavailablePosters implements PosterProvider {
  @override
  Future<Map<int, String>> postersForIds(Iterable<int> ids) async =>
      throw StateError('posters offline');
}
