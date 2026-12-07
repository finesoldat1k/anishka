import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Request { popular, search }

void main() {
  for (final request in _Request.values) {
    group(request.name, () {
      for (final refresh in [false, true]) {
        test('shares concurrent requests, refresh=$refresh', () async {
          final provider = _Metadata()..respond = () async => [_item(1)];
          final repository = _repository([provider]);
          if (refresh) await _load(repository, request);
          final gate = Completer<List<UnifiedMetadata>>();
          provider.respond = () => gate.future;

          final first = _load(repository, request, refresh: refresh);
          final second = _load(repository, request, refresh: refresh);
          if (refresh) {
            expect(_ids(await _load(repository, request)), [1]);
          }
          gate.complete([_item(2)]);

          expect(_ids(await first), [2]);
          expect(_ids(await second), [2]);
          expect(provider.calls, refresh ? 2 : 1);
        });
      }

      test('cache clear prevents late results from repopulating it', () async {
        final cache = UnifiedCache();
        final gate = Completer<List<UnifiedMetadata>>();
        final provider = _Metadata()..respond = () => gate.future;
        final repository = _repository([provider], cache: cache);

        final pending = _load(repository, request);
        cache.clear();
        gate.complete([_item(1)]);

        expect(_ids(await pending), [1]);
        expect(cache.hasFresh(_key(request)), isFalse);
      });

      test(
        'a previous request cannot replace data loaded after a clear',
        () async {
          final cache = UnifiedCache();
          final oldResponse = Completer<List<UnifiedMetadata>>();
          final freshResponse = Completer<List<UnifiedMetadata>>();
          final provider = _Metadata()..respond = () => oldResponse.future;
          final repository = _repository([provider], cache: cache);
          final old = _load(repository, request);
          cache.clear();
          provider.respond = () => freshResponse.future;
          final fresh = _load(repository, request);
          freshResponse.complete([_item(2)]);
          expect(_ids(await fresh), [2]);

          oldResponse.complete([_item(1)]);

          expect(_ids(await old), [1]);
          expect(_ids(await _load(repository, request)), [2]);
          expect(provider.calls, 2);
        },
      );

      test('callers cannot mutate lists shared through the cache', () async {
        final provider = _Metadata()..respond = () async => [_item(1)];
        final repository = _repository([provider]);

        final result = await _load(repository, request);

        expect(result.clear, throwsUnsupportedError);
        expect(_ids(await _load(repository, request)), [1]);
        expect(provider.calls, 1);
      });

      test('empty responses are cached and can be refreshed', () async {
        final provider = _Metadata();
        final repository = _repository([provider]);
        expect(await _load(repository, request), isEmpty);
        provider.respond = () async => [_item(1)];

        expect(await _load(repository, request), isEmpty);
        expect(provider.calls, 1);
        expect(_ids(await _load(repository, request, refresh: true)), [1]);
        expect(provider.calls, 2);
      });

      test('no enabled providers does not cache an empty response', () async {
        final cache = UnifiedCache();
        final provider = _Metadata()..respond = () async => [_item(1)];
        final registry = _registry([provider])
          ..setMetadataEnabled(provider.id, false);
        final repository = UnifiedRepository(registry: registry, cache: cache);

        expect(await _load(repository, request), isEmpty);
        expect(cache.hasFresh(_key(request)), isFalse);
        expect(provider.calls, 0);
        registry.setMetadataEnabled(provider.id, true);

        expect(_ids(await _load(repository, request)), [1]);
        expect(provider.calls, 1);
      });

      test(
        'shares poster enrichment and applies the limit before requesting it',
        () async {
          final provider = _Metadata()
            ..respond = () async => [_item(1), _item(2), _item(3)];
          final posters = _Posters();
          final repository = _repository([provider], posterFallback: posters);
          final first = _load(repository, request);
          await pumpEventQueue();
          expect(posters.requests, [
            [1, 2],
          ]);

          final second = _load(repository, request);
          posters.response.complete({1: 'https://cdn.example/poster-1.jpg'});

          final results = await Future.wait([first, second]);
          for (final result in results) {
            expect(_ids(result), [1, 2]);
            final poster = switch (result.first) {
              ShikimoriAnime anime => anime.posterUrl,
              UnifiedMetadata metadata => metadata.posterUrl,
              _ => null,
            };
            expect(poster, 'https://cdn.example/poster-1.jpg');
          }
          expect(provider.calls, 1);
          expect(posters.requests, hasLength(1));
        },
      );

      for (final emptyResponse in [false, true]) {
        test(
          'distinguishes empty responses from total failure, empty=$emptyResponse',
          () async {
            const error = ApiException('forbidden', statusCode: 403);
            final first = _Metadata('first')
              ..respond = () async {
                if (emptyResponse) return [];
                throw error;
              };
            final last = _Metadata('last')..respond = () async => throw error;
            final repository = _repository([first, last]);

            if (emptyResponse) {
              expect(await _load(repository, request), isEmpty);
              expect(await _load(repository, request), isEmpty);
              expect(first.calls, 1);
              expect(last.calls, 1);
            } else {
              await expectLater(
                _load(repository, request),
                throwsA(same(error)),
              );
              first.respond = () async => [_item(1)];
              last.respond = () async => [_item(1)];
              expect(_ids(await _load(repository, request)), [1]);
              expect(first.calls + last.calls, 3);
            }
          },
        );
      }
    });
  }

  test('cached metadata snapshots nested collections from providers', () async {
    final genres = ['action'];
    final studios = ['studio'];
    final screenshots = ['still.jpg'];
    final item = _item(1)
        .copyWith(genres: genres, studios: studios, screenshots: screenshots);
    final provider = _Metadata()..respond = () async => [item];
    final repository = _repository([provider]);

    final result = await repository.search(query: 'Anime', limit: 2);
    genres.add('comedy');
    studios.add('another studio');
    screenshots.add('late.jpg');

    expect(result.single.genres, ['action']);
    expect(result.single.studios, ['studio']);
    expect(result.single.screenshots, ['still.jpg']);
    expect(() => result.single.genres.add('drama'), throwsUnsupportedError);
    expect(() => result.single.studios.add('another'), throwsUnsupportedError);
    expect(() => result.single.screenshots.add('late'), throwsUnsupportedError);
    final cached = await repository.search(query: 'Anime', limit: 2);
    expect(cached.single.genres, ['action']);
    expect(cached.single.studios, ['studio']);
    expect(cached.single.screenshots, ['still.jpg']);
    expect(provider.calls, 1);
  });

  test('filtered search skips providers that cannot apply filters', () async {
    final unfiltered = _Metadata('plain')..respond = () async => [_item(1)];
    final filtered = _FilteredMetadata()..respond = () async => [_item(2)];
    final repository = _repository([unfiltered, filtered]);
    const filters = AnimeSearchFilters(kind: 'movie');

    expect(_ids(await repository.search(query: 'anime', filters: filters)), [
      2,
    ]);
    expect(unfiltered.calls, 0);
    expect(filtered.receivedFilters, [filters]);
  });

  test(
    'filtered provider failure does not return unfiltered results',
    () async {
      final unfiltered = _Metadata('plain')..respond = () async => [_item(1)];
      const failure = ApiException('offline', statusCode: 503);
      final filtered = _FilteredMetadata()..respond = () async => throw failure;
      final repository = _repository([unfiltered, filtered]);
      await expectLater(
        repository.search(
          query: 'anime',
          filters: const AnimeSearchFilters(kind: 'movie'),
        ),
        throwsA(same(failure)),
      );
      expect(unfiltered.calls, 0);
    },
  );
}

UnifiedMetadata _item(int id) =>
    UnifiedMetadata(id: id, shikimoriId: id, title: 'Anime $id');

Future<List<Object>> _load(
  UnifiedRepository repository,
  _Request request, {
  bool refresh = false,
}) => switch (request) {
  _Request.popular => repository.getPopular(limit: 2, refresh: refresh),
  _Request.search => repository.search(
    query: 'Anime',
    limit: 2,
    refresh: refresh,
  ),
};

Iterable<int> _ids(List<Object> items) => items.map(
  (item) => switch (item) {
    ShikimoriAnime anime => anime.id,
    UnifiedMetadata metadata => metadata.shikimoriId,
    _ => throw StateError('Unexpected catalog result: $item'),
  },
);

String _key(_Request request) => switch (request) {
  _Request.popular => CacheKeys.shikimoriPopular('popularity', null, null, 2),
  _Request.search => CacheKeys.shikimoriSearch('Anime', 2),
};

UnifiedRepository _repository(
  List<MetadataProvider> providers, {
  UnifiedCache? cache,
  PosterProvider? posterFallback,
}) => UnifiedRepository(
  registry: _registry(providers),
  cache: cache ?? UnifiedCache(),
  posterFallback: posterFallback,
);

ApiServiceRegistry _registry(List<MetadataProvider> providers) =>
    ApiServiceRegistry(
      metadata: MetadataProviderRegistry.create(
        providers: providers,
        enabledIds: providers.map((provider) => provider.id).toSet(),
      ),
      sources: SourceProviderRegistry.create(
        providers: const [],
        enabledIds: const {},
      ),
    );

class _Metadata implements CatalogMetadataProvider {
  _Metadata([this.id = 'catalog']);

  @override
  final String id;
  @override
  String get displayName => id;

  var calls = 0;
  Future<List<UnifiedMetadata>> Function() respond = () async => [];

  Future<List<UnifiedMetadata>> _respond() {
    calls++;
    return respond();
  }

  @override
  Future<List<UnifiedMetadata>> getPopular({
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) => _respond();

  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) => _respond();

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async => null;
  @override
  Future<List<String>> getScreenshots(int shikimoriId) async => [];
  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async => [];
}

class _Posters implements PosterProvider {
  final response = Completer<Map<int, String>>();
  final requests = <List<int>>[];

  @override
  Future<Map<int, String>> postersForIds(Iterable<int> ids) {
    requests.add(ids.toList());
    return response.future;
  }
}

class _FilteredMetadata extends _Metadata
    implements FilteredSearchMetadataProvider {
  _FilteredMetadata() : super('filtered');

  final receivedFilters = <AnimeSearchFilters>[];

  @override
  Future<List<UnifiedMetadata>> searchFiltered({
    required String query,
    int limit = 50,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) {
    receivedFilters.add(filters);
    return _respond();
  }

  @override
  Future<List<AnimeGenre>> getGenres() async => const [];
}
