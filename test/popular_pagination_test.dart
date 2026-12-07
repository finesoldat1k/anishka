import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/data/api/metadata/shikimori.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('popular pagination', () {
    test('airing title searches pass query and page to the API and cache each separately', () async {
      final adapter = _PagingAdapter();
      final repository = _repository(adapter);
      await repository.getPopular(
        query: '  Фрирен  ',
        status: 'ongoing',
        page: 1,
      );
      await repository.getPopular(query: 'Фрирен', status: 'ongoing', page: 2);
      await repository.getPopular(query: 'Магия', status: 'ongoing', page: 1);
      await repository.getPopular(query: 'фрирен', status: 'ongoing', page: 1);
      expect(adapter.pages, [1, 2, 1]);
      expect(adapter.requests.map((request) => request['search']), [
        'Фрирен',
        'Фрирен',
        'Магия',
      ]);
      expect(
        adapter.requests.every((request) => request['status'] == 'ongoing'),
        isTrue,
      );
    });

    test(
      'repository requests each page once and caches it separately',
      () async {
        final adapter = _PagingAdapter();
        final repository = _repository(adapter);

        final first = await repository.getPopular(
          limit: 2,
          page: 1,
          status: 'ongoing',
        );
        final second = await repository.getPopular(
          limit: 2,
          page: 2,
          status: 'ongoing',
        );

        expect(first.single.id, 101);
        expect(second.single.id, 202);
        expect(adapter.pages, [1, 2]);

        // Page one is served from the cache; no extra network request.
        await repository.getPopular(limit: 2, page: 1, status: 'ongoing');
        expect(adapter.pages, [1, 2]);
      },
    );

    for (final operation in ['search', 'popular', 'franchise']) {
      test('malformed rows preserve valid $operation results', () async {
        final adapter = _PagingAdapter()..includeMalformedRows = true;
        final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.one/api'))
          ..httpClientAdapter = adapter;
        final provider = Shikimori(dio: dio);

        final results = switch (operation) {
          'search' => await provider.search(query: 'anime'),
          'popular' => await provider.getPopular(),
          _ => await provider.getRelatedByFranchise('anime'),
        };

        expect(results, hasLength(1));
        expect(results.single.shikimoriId, 101);
      });
    }

    test('cache keys distinguish pages', () {
      expect(
        CacheKeys.shikimoriPopular('popularity', 'ongoing', null, 30, 1),
        isNot(CacheKeys.shikimoriPopular('popularity', 'ongoing', null, 30, 2)),
      );
    });

    test('cache keys distinguish filters containing delimiters', () {
      expect(
        CacheKeys.shikimoriPopular('popular|ongoing', null, null, 30),
        isNot(CacheKeys.shikimoriPopular('popular', 'ongoing', null, 30)),
      );
    });

    test('cache keys distinguish omitted filters from empty filters', () {
      expect(
        CacheKeys.shikimoriPopular('popularity', null, null, 30),
        isNot(CacheKeys.shikimoriPopular('popularity', '', null, 30)),
      );
      expect(
        CacheKeys.shikimoriPopular('popularity', null, null, 30),
        isNot(CacheKeys.shikimoriPopular('popularity', null, '', 30)),
      );
    });
  });
}

class _PagingAdapter implements HttpClientAdapter {
  final List<int> pages = [];
  final requests = <Map<String, dynamic>>[];
  bool includeMalformedRows = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final page = options.queryParameters['page'] as int? ?? 1;
    pages.add(page);
    requests.add(Map.of(options.queryParameters));
    final id = page * 100 + page;
    return ResponseBody.fromString(
      jsonEncode([
        if (includeMalformedRows) ...[
          null,
          'not an anime map',
          {'id': 'not-numeric', 'name': 'invalid id'},
        ],
        {
          'id': id,
          'name': 'anime $page',
          'russian': 'аниме $page',
          'kind': 'tv',
          'score': '8.0',
          'status': 'ongoing',
          'episodes': 12,
          'episodes_aired': 1,
          'image': <String, dynamic>{},
          'url': '/animes/$id',
        },
        if (includeMalformedRows) ...[
          {},
          {'id': 0},
          {'id': -1},
        ],
      ]),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

UnifiedRepository _repository(_PagingAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://shikimori.one/api'))
    ..httpClientAdapter = adapter;
  return UnifiedRepository(
    registry: ApiServiceRegistry(
      metadata: MetadataProviderRegistry.create(
        providers: [Shikimori(dio: dio)],
        enabledIds: {'shikimori'},
      ),
      sources: SourceProviderRegistry.create(
        providers: const [],
        enabledIds: const {},
      ),
    ),
    cache: UnifiedCache(),
  );
}
