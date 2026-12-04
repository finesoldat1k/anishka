import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/api/sources/embed/embed_http.dart';
import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/app_data_files_web.dart';
import 'package:anishka/utils/errors.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('malformed stream payloads are safe and do not become playable', () {
    final stream = ResolvedStream.fromJson({
      'url': 123,
      'kind': 7,
      'headers': {'Referer': null, 'Origin': 'https://source.example'},
      'variants': {
        'bad': 1,
        'null': null,
        '720': {'url': 'https://cdn.example/720.mp4'},
      },
    });
    expect(stream.isPlayable, isFalse);
    expect(stream.headers, {'Origin': 'https://source.example'});
    expect(stream.variants.keys, ['720']);
    for (final url in [
      '',
      '  ',
      '//cdn.example/a.mp4',
      '<html>error</html>',
      'javascript:alert(1)',
      'https:garbage',
    ]) {
      expect(ResolvedStream(url: url).isPlayable, isFalse, reason: url);
    }
  });

  test(
    'stream expiration detects both second and millisecond CDN signatures',
    () {
      final past = DateTime.now()
          .subtract(const Duration(minutes: 1))
          .millisecondsSinceEpoch;
      final future = DateTime.now()
          .add(const Duration(hours: 1))
          .millisecondsSinceEpoch;
      expect(
        ResolvedStream(
          url: 'https://cdn.example/a.m3u8?expires=${past ~/ 1000}',
        ).isExpired,
        isTrue,
      );
      expect(
        ResolvedStream(url: 'https://cdn.example/a.m3u8?exp=$past').isExpired,
        isTrue,
      );
      expect(
        ResolvedStream(url: 'https://cdn.example/a.m3u8?e=$future').isExpired,
        isFalse,
      );
      expect(
        const ResolvedStream(url: 'https://cdn.example/a.m3u8?e=2').expiresAt,
        isNull,
      );
    },
  );

  test('plain Kodik playlist URLs keep HTTP and signed query parameters', () {
    expect(
      decodeKodikUrl('http://cdn.example/a.m3u8'),
      'http://cdn.example/a.m3u8',
    );
    expect(
      decodeKodikUrl('//cdn.example/a.m3u8?token=x'),
      'https://cdn.example/a.m3u8?token=x',
    );
  });

  test(
    'API errors distinguish timeouts, rate limits and invalid responses',
    () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        expect(
          userMessage(
            DioException(requestOptions: RequestOptions(), type: type),
          ),
          contains('не отвечает'),
        );
      }
      final request = RequestOptions();
      final rateLimit = DioException(
        requestOptions: request,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: request, statusCode: 429),
      );
      expect(userMessage(rateLimit), contains('слишком много'));
      expect(
        userMessage(TimeoutException('timed out')),
        contains('не отвечает'),
      );
      expect(userMessage(const FormatException()), contains('разобрать'));
    },
  );

  test('cache errors reach all callers and allow subsequent retry', () async {
    final cache = UnifiedCache();
    final failed = cache.getOrLoad<int>(
      'only',
      () async => throw StateError('offline'),
      ttl: const Duration(minutes: 1),
    );
    await expectLater(failed, throwsStateError);
    await Future<void>.delayed(Duration.zero);
    expect(
      await cache.getOrLoad(
        'only',
        () async => 7,
        ttl: const Duration(minutes: 1),
      ),
      7,
    );
    final gate = Completer<int>();
    final one = cache.getOrLoad(
      'shared',
      () => gate.future,
      ttl: const Duration(minutes: 1),
    );
    final two = cache.getOrLoad(
      'shared',
      () async => 9,
      ttl: const Duration(minutes: 1),
    );
    final expectations = Future.wait([
      expectLater(one, throwsStateError),
      expectLater(two, throwsStateError),
    ]);
    gate.completeError(StateError('offline'));
    await expectations;
  });

  test(
    'predicate invalidation also invalidates requests not yet cached',
    () async {
      final cache = UnifiedCache();
      final gate = Completer<int>();
      final pending = cache.getOrLoad(
        'stream:pending',
        () => gate.future,
        ttl: const Duration(hours: 1),
      );
      cache.invalidateWhere((key) => key.startsWith('stream:'));
      gate.complete(1);
      expect(await pending, 1);
      expect(cache.hasFresh('stream:pending'), isFalse);
    },
  );

  group('stream resolution', () {
    late _LazySource provider;
    late AppServices services;
    final episode = AnimeEpisode.fromJson({
      'id': 'lazy:1',
      'ordinal': 1,
      'resolver_source': 'lazy',
      'resolver_id': 'episode-1',
    });
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      provider = _LazySource();
      services = AppServices(
        prefs: await SharedPreferences.getInstance(),
        sourceProviders: [provider],
        metadataProviders: const [],
        embedResolvers: EmbedResolverRegistry(),
        streamResolutionTimeout: const Duration(milliseconds: 100),
      );
    });
    tearDown(() => services.dispose());

    test('deduplicates requests and reuses variant headers', () async {
      final gate = Completer<ResolvedStream?>();
      provider.resolve = () => gate.future;
      final one = services.resolveStreamDetailed(episode);
      final two = services.resolveStreamDetailed(episode);
      const stream = ResolvedStream(
        url: 'https://cdn.example/1080.m3u8',
        quality: '1080',
        headers: {'Referer': 'https://source.example/'},
        variants: {
          '480': ResolvedStream(
            url: 'https://cdn.example/480.m3u8',
            quality: '480',
            headers: {'Referer': 'https://source.example/'},
          ),
        },
      );
      gate.complete(stream);
      final resolved = await Future.wait([one, two]);
      expect(resolved.map((item) => item?.url), [stream.url, stream.url]);
      expect(identical(resolved.first, resolved.last), isTrue);
      expect(resolved.first, isNot(same(stream)));
      final variant = await services.resolveStreamDetailed(
        episode,
        quality: '480',
      );
      expect(variant!.quality, '480');
      expect(variant.headers, stream.headers);
      expect(provider.calls, 1);
    });

    test('failures are not negatively cached', () async {
      provider.resolve = () async =>
          const ResolvedStream(url: '<html>blocked</html>');
      expect(await services.resolveStreamDetailed(episode), isNull);
      provider.resolve = () async =>
          const ResolvedStream(url: 'https://cdn.example/fresh.mp4');
      expect(
        (await services.resolveStreamDetailed(episode))?.isPlayable,
        isTrue,
      );
      expect(provider.calls, 2);
    });

    test(
      'recording a library preference does not interrupt playback lookup',
      () async {
        final gate = Completer<ResolvedStream?>();
        provider.resolve = () => gate.future;
        final pending = services.resolveStreamDetailed(episode);
        await services.recordSourceSelection('lazy');
        gate.complete(
          const ResolvedStream(url: 'https://cdn.example/fresh.mp4'),
        );
        expect((await pending)?.url, contains('fresh'));
        expect(services.sourceUsage['lazy'], 1);
      },
    );

    test('the complete resolver flow has one shared timeout budget', () async {
      provider.resolve = () => Completer<ResolvedStream?>().future;
      final watch = Stopwatch()..start();
      expect(await services.resolveStreamDetailed(episode), isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    });
  });

  test(
    'legacy metadata preferences cannot disable registered providers',
    () async {
      SharedPreferences.setMockInitialValues({
        'enabled_metadata_providers': <String>[],
      });
      final provider = _Metadata();
      final services = AppServices(
        prefs: await SharedPreferences.getInstance(),
        metadataProviders: [provider],
        sourceProviders: const [],
      );
      addTearDown(services.dispose);
      expect(services.enabledMetadata, [provider]);
      expect(
        await services.repository.search(query: 'after', limit: 1),
        hasLength(1),
      );
      expect(provider.calls, 1);
    },
  );

  test(
    'search caches are separated by limit and permanent errors are not retried',
    () async {
      final provider = _Metadata();
      final repository = UnifiedRepository(
        registry: ApiServiceRegistry(
          metadata: MetadataProviderRegistry.create(
            providers: [provider],
            enabledIds: {'meta'},
          ),
          sources: SourceProviderRegistry.create(providers: [], enabledIds: {}),
        ),
        cache: UnifiedCache(),
      );
      expect(await repository.search(query: 'test', limit: 1), hasLength(1));
      expect(await repository.search(query: 'test', limit: 3), hasLength(3));
      expect(provider.calls, 2);
      provider.error = const ApiException('forbidden', statusCode: 403);
      await expectLater(
        repository.search(query: 'offline'),
        throwsA(isA<ApiException>()),
      );
      expect(provider.calls, 3);
    },
  );

  for (final useConfig in [false, true]) {
    for (final replaceUsage in [false, true]) {
      test(
        'service restore snapshots ${replaceUsage ? 'replaced' : 'mutated'} '
        'usage with ${useConfig ? 'config' : 'preferences'} storage',
        () async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final config = useConfig
              ? await AppConfigStore.open(
                  files: BrowserAppDataFiles(prefs),
                  themeIds: const {'graphite'},
                )
              : null;
          if (config != null) addTearDown(config.dispose);
          final services = AppServices(
            prefs: prefs,
            config: config,
            metadataProviders: const [],
            sourceProviders: const [],
          );
          addTearDown(services.dispose);
          final usage = {'kodik': 4, 'yani': 2};
          final settings = services.toBackupJson()..['videoUsage'] = usage;

          final restoring = services.restoreBackup(settings);
          if (replaceUsage) {
            settings
              ..clear()
              ..['videoUsage'] = {'sibnet': 99};
          } else {
            usage
              ..clear()
              ..['sibnet'] = 99;
          }
          await restoring;

          expect(services.sourceUsage, {'kodik': 4, 'yani': 2});
          final restored = AppServices(
            prefs: prefs,
            config: config,
            metadataProviders: const [],
            sourceProviders: const [],
          );
          addTearDown(restored.dispose);
          expect(restored.sourceUsage, {'kodik': 4, 'yani': 2});
        },
      );
    }
  }

  for (final kind in ['metadata', 'source']) {
    test('config import retains the original $kind provider list', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final config = await AppConfigStore.open(
        files: BrowserAppDataFiles(prefs),
        themeIds: const {'graphite'},
      );
      addTearDown(config.dispose);
      final metadata = _Metadata();
      final source = _LazySource();
      final metadataProviders = <MetadataProvider>[metadata];
      final sourceProviders = <SourceProvider>[source];
      final services = AppServices(
        prefs: prefs,
        config: config,
        metadataProviders: metadataProviders,
        sourceProviders: sourceProviders,
      );
      addTearDown(services.dispose);

      if (kind == 'metadata') {
        metadataProviders
          ..clear()
          ..add(_Metadata());
      } else {
        sourceProviders
          ..clear()
          ..add(_LazySource());
      }
      expect(services.enabledMetadata, [metadata]);
      expect(services.enabledSources, [source]);

      await config.importJson(
        await config.exportJson(),
        themeIds: const {'graphite'},
      );

      expect(services.enabledMetadata, [metadata]);
      expect(services.enabledSources, [source]);
    });
  }
}

class _LazySource implements SourceProvider, StreamResolvableSourceProvider {
  var calls = 0;
  Future<ResolvedStream?> Function() resolve = () async => null;
  @override
  String get id => 'lazy';
  @override
  String get displayName => id;
  @override
  Future<ResolvedStream?> resolveStream(
    String sourceId, {
    int? ordinal,
    String quality = 'auto',
  }) {
    calls++;
    return resolve();
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;
  @override
  Future<List<UnifiedSource>> search(String query) async => [];
  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => [];
}

class _Metadata implements MetadataProvider {
  var calls = 0;
  ApiException? error;
  @override
  String get id => 'meta';
  @override
  String get displayName => id;
  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) async {
    calls++;
    if (error != null) throw error!;
    return List.generate(
      limit,
      (i) => UnifiedMetadata(id: i + 1, shikimoriId: i + 1, title: 'test $i'),
    );
  }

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
