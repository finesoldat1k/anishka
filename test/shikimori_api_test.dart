import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/config/shikimori_config.dart';
import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/shikimori.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _JsonAdapter adapter;
  late Shikimori provider;

  setUp(() {
    adapter = _JsonAdapter();
    final dio = Dio(BaseOptions(baseUrl: ShikimoriConfig.apiBase))
      ..httpClientAdapter = adapter;
    addTearDown(dio.close);
    provider = Shikimori(dio: dio);
  });

  test(
    'catalog endpoints distinguish invalid responses from empty lists',
    () async {
      final requests = <Future<List<UnifiedMetadata>> Function()>[
        () => provider.search(query: 'anime'),
        () => provider.getPopular(),
        () => provider.getRelatedByFranchise('anime'),
      ];
      for (final request in requests) {
        for (final data in [
          null,
          'invalid',
          {'error': 'unavailable'},
        ]) {
          adapter.data = data;
          await expectLater(request(), throwsFormatException);
        }
        adapter.data = [];
        expect(await request(), isEmpty);
      }
    },
  );

  test('details reject malformed responses and invalid identities', () async {
    for (final data in [
      null,
      [],
      'invalid',
      {},
      {'id': 'invalid'},
      {'id': 0},
      {'id': -1},
      {'id': 43, 'name': 'another anime'},
    ]) {
      adapter.data = data;
      await expectLater(provider.getDetails(42), throwsFormatException);
    }

    adapter.data = {'id': '42', 'name': 'Requested anime'};
    final details = await provider.getDetails(42);
    expect(details?.shikimoriId, 42);
    expect(details?.title, 'requested anime');
  });

  for (final invalidId in [null, 43]) {
    test(
      'details with ID $invalidId are not cached and allow recovery',
      () async {
        SharedPreferences.setMockInitialValues({});
        final disk = PersistentCache(await SharedPreferences.getInstance());
        final cache = UnifiedCache()..usePersistent(disk);
        final repository = UnifiedRepository(
          registry: ApiServiceRegistry(
            metadata: MetadataProviderRegistry.create(
              providers: [provider],
              enabledIds: {'shikimori'},
            ),
            sources: SourceProviderRegistry.create(
              providers: const [],
              enabledIds: const {},
            ),
          ),
          cache: cache,
        );
        adapter.data = {'id': invalidId, 'name': 'invalid details'};

        expect(await repository.getBaseDetails(42), isNull);
        expect(adapter.requests, 1);
        expect(cache.hasFresh(CacheKeys.shikimoriDetails(42)), isFalse);
        expect(disk.readEntry(CacheKeys.shikimoriDetails(42)), isNull);

        adapter.data = {'id': 42, 'name': 'Recovered anime'};
        final recovered = await repository.getBaseDetails(42);
        expect(recovered?.shikimoriId, 42);
        expect(recovered?.title, 'recovered anime');
        expect(adapter.requests, 2);
      },
    );
  }

  test('screenshots retain valid image paths among malformed rows', () async {
    adapter.data = [
      null,
      'invalid',
      {},
      {'original': null},
      {'original': 42},
      {'original': false},
      {'original': []},
      {'original': {}},
      {'original': '  '},
      {'original': ' /system/screenshots/one.jpg '},
      {'original': 'https://cdn.example/two.jpg'},
      {'original': '//cdn.example/three.jpg'},
    ];

    expect(await provider.getScreenshots(42), [
      '${ShikimoriConfig.imageBase}/system/screenshots/one.jpg',
      'https://cdn.example/two.jpg',
      'https://cdn.example/three.jpg',
    ]);
  });

  test(
    'screenshots reject invalid responses instead of treating them as empty',
    () async {
      adapter.data = {'error': 'unavailable'};
      await expectLater(provider.getScreenshots(42), throwsFormatException);

      adapter.data = [];
      expect(await provider.getScreenshots(42), isEmpty);
    },
  );

  test('missing details and screenshots retain their 404 behavior', () async {
    adapter.statusCode = 404;

    expect(await provider.getDetails(42), isNull);
    expect(await provider.getScreenshots(42), isEmpty);
    await expectLater(
      provider.search(query: 'anime'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          404,
        ),
      ),
    );
  });
}

class _JsonAdapter implements HttpClientAdapter {
  Object? data;
  int statusCode = 200;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    return ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
