import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/metadata_provider.dart';
import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/repositories/loaders/anime_metadata_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const loader = AnimeMetadataLoader();
  const metadata = UnifiedMetadata(
    id: 42,
    shikimoriId: 42,
    title: 'Test Anime',
  );

  test(
    'catalog capability receives pagination and structured filters',
    () async {
      final provider = _Catalog(
        onPopular: () async => [
          metadata,
          const UnifiedMetadata(id: 0, shikimoriId: 0, title: 'Invalid'),
        ],
      );

      final items = await loader.loadPopular(
        provider,
        limit: 15,
        page: 3,
        order: 'ranked',
        status: 'ongoing',
        kind: 'tv',
      );

      expect(items, [metadata]);
      expect(provider.requests, [(15, 3, 'ranked', 'ongoing', 'tv')]);
      expect(provider.searches, isEmpty);
    },
  );

  test(
    'catalog retries a transient failure but does not retry rate limits',
    () async {
      var attempts = 0;
      final transient = _Catalog(
        onPopular: () async {
          if (++attempts == 1) {
            throw const ApiException('offline', statusCode: 503);
          }
          return [metadata];
        },
      );
      expect(
        await loader.loadPopular(
          transient,
          limit: 1,
          page: 1,
          order: 'popularity',
        ),
        [metadata],
      );
      expect(transient.requests, hasLength(2));

      const error = ApiException('rate limited', statusCode: 429);
      final limited = _Catalog(onPopular: () async => throw error);
      await expectLater(
        loader.loadPopular(limited, limit: 1, page: 1, order: 'popularity'),
        throwsA(same(error)),
      );
      expect(limited.requests, hasLength(1));
    },
  );

  test(
    'providers without catalog capability use the existing search fallback',
    () async {
      final provider = _Metadata(onSearch: (_, _) async => [metadata]);

      final items = await loader.loadPopular(
        provider,
        limit: 10,
        page: 1,
        order: 'popularity',
      );

      expect(items, [metadata]);
      expect(provider.searches, [('popular', 10)]);
    },
  );

  test(
    'fallback title search chooses priority over completion order',
    () async {
      final firstResult = Completer<List<UnifiedMetadata>>();
      final secondResult = Completer<List<UnifiedMetadata>>();
      final first = _Metadata(onSearch: (_, _) => firstResult.future);
      final second = _Metadata(onSearch: (_, _) => secondResult.future);

      final loading = loader.searchDetails(
        providers: [first, second],
        title: 'Test Anime',
      );
      expect(first.searches, [('Test Anime', 5)]);
      expect(second.searches, [('Test Anime', 5)]);
      secondResult.complete([metadata.copyWith(id: 200)]);
      await pumpEventQueue();
      firstResult.complete([
        const UnifiedMetadata(id: 0, shikimoriId: 0, title: ''),
        metadata,
      ]);

      expect(await loading, same(metadata));
    },
  );

  test(
    'fallback title search tolerates unavailable and empty providers',
    () async {
      final broken = _Metadata(
        onSearch: (_, _) async => throw StateError('offline'),
      );
      final empty = _Metadata();
      final working = _Metadata(onSearch: (_, _) async => [metadata]);

      expect(
        await loader.searchDetails(
          providers: [broken, empty, working],
          title: 'Test Anime',
        ),
        same(metadata),
      );
      expect(
        await loader.searchDetails(
          providers: [broken, empty],
          title: 'Test Anime',
        ),
        isNull,
      );
    },
  );

  test(
    'enrichment failures and timeouts retain the successful metadata',
    () async {
      const fastLoader = AnimeMetadataLoader(
        timeout: Duration(milliseconds: 1),
      );
      final broken = _Metadata(
        onDetails: (_) async => throw StateError('offline'),
      );
      final slow = _Metadata(
        onDetails: (_) => Completer<UnifiedMetadata?>().future,
      );
      final working = _Metadata(onDetails: (_) async => metadata);

      final items = await fastLoader.loadEnrichments(
        shikimoriId: 42,
        providers: [broken, slow, working],
      );

      expect(items, [metadata]);
      expect(broken.detailIds, [42]);
      expect(slow.detailIds, [42]);
      expect(working.detailIds, [42]);
    },
  );

  test(
    'enrichment priority is stable and the returned list is read-only',
    () async {
      final firstResult = Completer<UnifiedMetadata?>();
      final secondResult = Completer<UnifiedMetadata?>();
      final first = _Metadata(onDetails: (_) => firstResult.future);
      final second = _Metadata(onDetails: (_) => secondResult.future);
      final loading = loader.loadEnrichments(
        shikimoriId: 42,
        providers: [first, second],
      );

      secondResult.complete(metadata.copyWith(id: 200));
      await pumpEventQueue();
      firstResult.complete(metadata);

      final items = await loading;
      expect(items.map((item) => item.id), [42, 200]);
      expect(() => items.clear(), throwsUnsupportedError);
    },
  );
}

class _Metadata implements MetadataProvider {
  _Metadata({this.onSearch, this.onDetails});

  @override
  String get id => 'metadata';
  @override
  String get displayName => id;

  final Future<List<UnifiedMetadata>> Function(String, int)? onSearch;
  final Future<UnifiedMetadata?> Function(int)? onDetails;
  final searches = <(String, int)>[];
  final detailIds = <int>[];

  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) async {
    searches.add((query, limit));
    final search = onSearch;
    return search == null ? const [] : search(query, limit);
  }

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async {
    detailIds.add(shikimoriId);
    return onDetails?.call(shikimoriId);
  }

  @override
  Future<List<String>> getScreenshots(int shikimoriId) async => const [];

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async => const [];
}

class _Catalog extends _Metadata implements CatalogMetadataProvider {
  _Catalog({required this.onPopular});

  final Future<List<UnifiedMetadata>> Function() onPopular;
  final requests = <(int, int, String, String?, String?)>[];

  @override
  Future<List<UnifiedMetadata>> getPopular({
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) {
    requests.add((limit, page, order, status, kind));
    return onPopular();
  }
}
