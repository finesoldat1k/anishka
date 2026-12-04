import 'dart:async';

import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:flutter_test/flutter_test.dart';

enum _Request { screenshots, franchise }

void main() {
  for (final request in _Request.values) {
    group(request.name, () {
      for (final refresh in [false, true]) {
        test('shares concurrent requests, refresh=$refresh', () async {
          final provider = _Metadata()..respond = () async => ['cached'];
          final repository = _repository([provider]);
          if (refresh) await _load(repository, request);
          final response = Completer<List<String>>();
          provider.respond = () => response.future;

          final first = _load(repository, request, refresh: refresh);
          final second = _load(repository, request, refresh: refresh);
          if (refresh) {
            expect(_values(await _load(repository, request)), ['cached']);
          }
          response.complete(['fresh']);

          final results = await Future.wait([first, second]);
          for (final result in results) {
            expect(_values(result), ['fresh']);
          }
          expect(results.last, same(results.first));
          expect(provider.calls, refresh ? 2 : 1);
        });
      }

      for (final clearAll in [false, true]) {
        test(
          'late results cannot refill an invalidated cache, all=$clearAll',
          () async {
            final cache = UnifiedCache();
            final response = Completer<List<String>>();
            final provider = _Metadata()..respond = () => response.future;
            final repository = _repository([provider], cache: cache);

            final pending = _load(repository, request);
            if (clearAll) {
              cache.clear();
            } else {
              cache.invalidate(_key(request));
            }
            response.complete(['old']);

            expect(_values(await pending), ['old']);
            expect(cache.hasFresh(_key(request)), isFalse);
          },
        );
      }

      test(
        'a late response cannot replace data loaded after a clear',
        () async {
          final cache = UnifiedCache();
          final oldResponse = Completer<List<String>>();
          final freshResponse = Completer<List<String>>();
          final provider = _Metadata()..respond = () => oldResponse.future;
          final repository = _repository([provider], cache: cache);
          final old = _load(repository, request);
          cache.clear();
          provider.respond = () => freshResponse.future;
          final fresh = _load(repository, request);
          freshResponse.complete(['fresh']);
          expect(_values(await fresh), ['fresh']);

          oldResponse.complete(['old']);

          expect(_values(await old), ['old']);
          expect(_values(await _load(repository, request)), ['fresh']);
          expect(provider.calls, 2);
        },
      );

      test('cached lists cannot be changed by callers or providers', () async {
        final payload = ['first'];
        final provider = _Metadata()..respond = () async => payload;
        final repository = _repository([provider]);

        final result = await _load(repository, request);
        payload.add('second');

        expect(result.clear, throwsUnsupportedError);
        expect(_values(await _load(repository, request)), ['first']);
        expect(provider.calls, 1);
      });

      test('empty responses are cached and can be refreshed', () async {
        final provider = _Metadata();
        final repository = _repository([provider]);
        expect(await _load(repository, request), isEmpty);
        provider.respond = () async => ['fresh'];

        expect(await _load(repository, request), isEmpty);
        expect(provider.calls, 1);
        expect(_values(await _load(repository, request, refresh: true)), [
          'fresh',
        ]);
        expect(provider.calls, 2);
      });

      test(
        'provider failures return an empty list without caching it',
        () async {
          final cache = UnifiedCache();
          final response = Completer<List<String>>();
          final provider = _Metadata()..respond = () => response.future;
          final repository = _repository([provider], cache: cache);
          final first = _load(repository, request);
          final second = _load(repository, request);
          response.completeError(StateError('offline'));

          expect(await first, isEmpty);
          expect(await second, isEmpty);
          expect(provider.calls, 1);
          expect(cache.hasFresh(_key(request)), isFalse);
          provider.respond = () async => ['recovered'];

          expect(_values(await _load(repository, request)), ['recovered']);
          expect(provider.calls, 2);
        },
      );

      test('a failed refresh preserves an existing cached result', () async {
        final provider = _Metadata()..respond = () async => ['cached'];
        final repository = _repository([provider]);
        await _load(repository, request);
        provider.respond = () async => throw StateError('offline');

        expect(await _load(repository, request, refresh: true), isEmpty);
        expect(_values(await _load(repository, request)), ['cached']);
        expect(provider.calls, 2);
      });

      testWidgets('timed out providers do not block a later retry', (
        tester,
      ) async {
        final cache = UnifiedCache();
        final response = Completer<List<String>>();
        final provider = _Metadata()..respond = () => response.future;
        final repository = _repository([provider], cache: cache);

        final pending = _load(repository, request);
        await tester.pump(const Duration(seconds: 6));

        expect(await pending, isEmpty);
        expect(cache.hasFresh(_key(request)), isFalse);
        provider.respond = () async => ['recovered'];
        expect(_values(await _load(repository, request)), ['recovered']);
        expect(provider.calls, 2);
        response.complete(['late']);
        await tester.pump();
        expect(_values(await _load(repository, request)), ['recovered']);
      });

      test(
        'missing enabled providers do not cache an empty response',
        () async {
          final cache = UnifiedCache();
          final provider = _Metadata()..respond = () async => ['fresh'];
          final registry = _registry([provider])
            ..setMetadataEnabled(provider.id, false);
          final repository = UnifiedRepository(
            registry: registry,
            cache: cache,
          );

          expect(await _load(repository, request), isEmpty);
          expect(provider.calls, 0);
          expect(cache.hasFresh(_key(request)), isFalse);
          registry.setMetadataEnabled(provider.id, true);

          expect(_values(await _load(repository, request)), ['fresh']);
          expect(provider.calls, 1);
        },
      );
    });
  }

  for (final primaryFails in [false, true]) {
    test('screenshots fall back to Yani, primaryFails=$primaryFails', () async {
      final primary = _Metadata()
        ..respond = () async {
          if (primaryFails) throw StateError('offline');
          return [];
        };
      final fallback = _Metadata('yani')..respond = () async => ['fallback'];
      final repository = _repository([fallback, primary]);

      expect(await repository.getScreenshots(42), ['fallback']);
      expect(await repository.getScreenshots(42), ['fallback']);
      expect(primary.calls, 1);
      expect(fallback.calls, 1);
    });
  }

  test('screenshots stop at the first non-empty provider', () async {
    final primary = _Metadata()..respond = () async => ['primary'];
    final fallback = _Metadata('yani')..respond = () async => ['fallback'];
    final repository = _repository([primary, fallback]);

    expect(await repository.getScreenshots(42), ['primary']);
    expect(primary.screenshotIds, [42]);
    expect(fallback.calls, 0);
  });

  test('optional requests preserve configured metadata priority', () async {
    final shikimori = _Metadata()..respond = () async => ['shikimori'];
    final yani = _Metadata('yani')..respond = () async => ['yani'];
    final registry = _registry([shikimori, yani]);
    registry.metadata.setPriorityOrder(['yani', 'shikimori']);
    final repository = UnifiedRepository(
      registry: registry,
      cache: UnifiedCache(),
    );

    expect(await repository.getScreenshots(42), ['yani']);
    expect(shikimori.calls, 0);
    expect(_values(await repository.getRelatedByFranchise('test')), [
      'shikimori',
    ]);
    expect(registry.enabledMetadata.map((provider) => provider.id), [
      'yani',
      'shikimori',
    ]);
  });

  test(
    'a successful empty screenshot response is cached despite other failures',
    () async {
      final primary = _Metadata()
        ..respond = () async => throw StateError('offline');
      final fallback = _Metadata('yani');
      final cache = UnifiedCache();
      final repository = _repository([primary, fallback], cache: cache);

      expect(await repository.getScreenshots(42), isEmpty);
      expect(await repository.getScreenshots(42), isEmpty);
      expect(cache.hasFresh(CacheKeys.shikimoriScreenshots(42)), isTrue);
      expect(primary.calls, 1);
      expect(fallback.calls, 1);
    },
  );

  test('unrelated metadata providers receive no optional requests', () async {
    final provider = _Metadata('other')..respond = () async => ['unexpected'];
    final cache = UnifiedCache();
    final repository = _repository([provider], cache: cache);

    expect(await repository.getScreenshots(42), isEmpty);
    expect(await repository.getRelatedByFranchise('test'), isEmpty);
    expect(provider.calls, 0);
    expect(cache.getStats().totalEntries, 0);
  });

  test(
    'invalid screenshot IDs do not call providers or create cache entries',
    () async {
      final provider = _Metadata();
      final cache = UnifiedCache();
      final repository = _repository([provider], cache: cache);

      expect(await repository.getScreenshots(0), isEmpty);
      expect(await repository.getScreenshots(-1), isEmpty);
      expect(provider.calls, 0);
      expect(cache.getStats().totalEntries, 0);
    },
  );

  test(
    'blank franchises and non-positive limits do not call providers',
    () async {
      final provider = _Metadata();
      final cache = UnifiedCache();
      final repository = _repository([provider], cache: cache);

      expect(await repository.getRelatedByFranchise('  '), isEmpty);
      expect(await repository.getRelatedByFranchise('test', limit: 0), isEmpty);
      expect(
        await repository.getRelatedByFranchise('test', limit: -1),
        isEmpty,
      );
      expect(provider.calls, 0);
      expect(cache.getStats().totalEntries, 0);
    },
  );

  test(
    'franchise names are trimmed and results respect the requested limit',
    () async {
      final provider = _Metadata()..respond = () async => ['first', 'second'];
      final repository = _repository([provider]);

      expect(
        _values(await repository.getRelatedByFranchise('  test  ', limit: 1)),
        ['first'],
      );
      expect(
        _values(await repository.getRelatedByFranchise('test', limit: 1)),
        ['first'],
      );
      expect(provider.franchises, [('test', 1)]);
    },
  );

  test(
    'different anime IDs and franchise limits have separate cache entries',
    () async {
      final provider = _Metadata();
      provider.respond = () async => ['response ${provider.calls}'];
      final repository = _repository([provider]);

      expect(await repository.getScreenshots(1), ['response 1']);
      expect(await repository.getScreenshots(2), ['response 2']);
      expect(await repository.getScreenshots(1), ['response 1']);
      expect(
        _values(await repository.getRelatedByFranchise('test', limit: 1)),
        ['response 3'],
      );
      expect(
        _values(await repository.getRelatedByFranchise('test', limit: 2)),
        ['response 4'],
      );
      expect(
        _values(await repository.getRelatedByFranchise('test', limit: 1)),
        ['response 3'],
      );
      expect(provider.calls, 4);
    },
  );
}

Future<List<Object>> _load(
  UnifiedRepository repository,
  _Request request, {
  bool refresh = false,
}) => switch (request) {
  _Request.screenshots => repository.getScreenshots(42, refresh: refresh),
  _Request.franchise => repository.getRelatedByFranchise(
    'test',
    refresh: refresh,
  ),
};

Iterable<String> _values(List<Object> items) => items.map(
  (item) => switch (item) {
    String url => url,
    UnifiedMetadata metadata => metadata.title,
    _ => throw StateError('Unexpected optional metadata: $item'),
  },
);

String _key(_Request request) => switch (request) {
  _Request.screenshots => CacheKeys.shikimoriScreenshots(42),
  _Request.franchise => CacheKeys.shikimoriFranchise('test', 30),
};

UnifiedRepository _repository(
  List<MetadataProvider> providers, {
  UnifiedCache? cache,
}) => UnifiedRepository(
  registry: _registry(providers),
  cache: cache ?? UnifiedCache(),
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

class _Metadata implements MetadataProvider {
  _Metadata([this.id = 'shikimori']);

  @override
  final String id;
  @override
  String get displayName => id;

  var calls = 0;
  final screenshotIds = <int>[];
  final franchises = <(String, int)>[];
  Future<List<String>> Function() respond = () async => [];

  Future<List<String>> _respond() {
    calls++;
    return respond();
  }

  @override
  Future<List<String>> getScreenshots(int shikimoriId) {
    screenshotIds.add(shikimoriId);
    return _respond();
  }

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async {
    franchises.add((franchise, limit));
    return [
      for (final (index, title) in (await _respond()).indexed)
        UnifiedMetadata(id: index + 1, shikimoriId: index + 1, title: title),
    ];
  }

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async => null;
  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) async => [];
}
