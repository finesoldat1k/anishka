import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late UnifiedCache cache;
  late _RefreshingSource provider;
  late UnifiedRepository repository;

  setUp(() {
    cache = UnifiedCache();
    provider = _RefreshingSource();
    repository = UnifiedRepository(
      registry: ApiServiceRegistry(
        metadata: MetadataProviderRegistry.create(
          providers: const [],
          enabledIds: const {},
        ),
        sources: SourceProviderRegistry.create(
          providers: [provider],
          enabledIds: {provider.id},
        ),
      ),
      cache: cache,
      streamResolverDetailed: (episode, {required quality}) async {
        final key = CacheKeys.resolvedStreamDetail(
          episode.resolverSource!,
          episode.resolverId!,
          quality,
          ordinal: episode.ordinal,
        );
        return cache.getOrLoad(
          key,
          () async =>
              const ResolvedStream(url: 'https://cdn.example/fresh.m3u8'),
          ttl: const Duration(hours: 1),
        );
      },
    );
  });

  test(
    'retry invalidates every cached quality in the shared resolver cache',
    () async {
      final episode = AnimeEpisode.fromJson({
        'id': 'lazy-2',
        'ordinal': 2,
        'resolver_source': 'lazy',
        'resolver_id': 'episode-2',
      });
      for (final quality in ['auto', '1080', '720', '480']) {
        cache.set(
          CacheKeys.resolvedStreamDetail(
            'lazy',
            'episode-2',
            quality,
            ordinal: 2,
          ),
          const ResolvedStream(url: 'https://cdn.example/expired.m3u8'),
          ttl: const Duration(hours: 1),
        );
      }
      final other = CacheKeys.resolvedStreamDetail('lazy', 'episode-20', '720');
      final sameResolverIdOtherOrdinal = CacheKeys.resolvedStreamDetail(
        'lazy',
        'episode-2',
        '720',
        ordinal: 3,
      );
      final overlappingResolverId = CacheKeys.resolvedStreamDetail(
        'lazy',
        'episode-2:2',
        '720',
        ordinal: 1,
      );
      cache.set(other, 'unrelated', ttl: const Duration(hours: 1));
      cache.set(
        sameResolverIdOtherOrdinal,
        'other episode',
        ttl: const Duration(hours: 1),
      );
      cache.set(
        overlappingResolverId,
        'other resolver ID',
        ttl: const Duration(hours: 1),
      );
      final old = await repository.resolveStreamDetailed(
        episode,
        quality: '720',
      );
      expect(old!.url, contains('expired'));

      final refreshed = await repository.refreshPlaybackEpisode(
        episode,
        releaseId: 42,
      );
      expect(identical(refreshed, episode), isTrue);
      for (final quality in ['auto', '1080', '720', '480']) {
        expect(
          cache.hasFresh(
            CacheKeys.resolvedStreamDetail(
              'lazy',
              'episode-2',
              quality,
              ordinal: 2,
            ),
          ),
          isFalse,
        );
      }
      expect(cache.get<String>(other), 'unrelated');
      expect(cache.get<String>(sameResolverIdOtherOrdinal), 'other episode');
      expect(cache.get<String>(overlappingResolverId), 'other resolver ID');
      final fresh = await repository.resolveStreamDetailed(
        episode,
        quality: '720',
      );
      expect(fresh!.url, 'https://cdn.example/fresh.m3u8');
      expect(provider.requests, isEmpty);
    },
  );

  test('direct URL retry refreshes the same source and episode', () async {
    final original = AnimeEpisode.fromJson({
      'id': 'direct-2',
      'ordinal': 2,
      'hls_720': 'https://cdn.example/expired.m3u8',
    });
    final fresh = await repository.refreshPlaybackEpisode(
      original,
      source: _source(original),
      releaseId: 42,
    );
    expect(provider.requests, ['direct:42']);
    expect(fresh.ordinal, 2);
    expect(fresh.hls720, 'https://cdn.example/fresh-2.m3u8');
    expect(fresh.streamHeaders, {'Referer': 'https://source.example/'});
  });

  for (final unusable in [
    '<html>unavailable</html>',
    'https://cdn.example/expired.m3u8?expires=1000000000',
  ]) {
    test(
      'a bad direct quality does not hide a usable rendition: $unusable',
      () async {
        final episode = AnimeEpisode.fromJson({
          'id': 'direct-2',
          'ordinal': 2,
          'hls_1080': unusable,
          'hls_720': 'https://cdn.example/720.m3u8',
          'stream_headers': {'Referer': 'https://source.example/'},
        });

        for (final quality in ['auto', '1080']) {
          final result = await repository.resolveStreamDetailed(
            episode,
            quality: quality,
          );
          expect(result?.url, 'https://cdn.example/720.m3u8');
          expect(result?.quality, '720');
          expect(result?.headers, episode.streamHeaders);
        }
        expect(provider.requests, isEmpty);
      },
    );

    test(
      'a bad direct URL does not block the injected resolver: $unusable',
      () async {
        final episode = AnimeEpisode.fromJson({
          'id': 'lazy-2',
          'ordinal': 2,
          'hls_720': unusable,
          'resolver_source': 'lazy',
          'resolver_id': 'episode-2',
        });

        final result = await repository.resolveStreamDetailed(
          episode,
          quality: '720',
        );
        expect(result?.url, 'https://cdn.example/fresh.m3u8');
        expect(provider.requests, isEmpty);
      },
    );
  }

  test('failed metadata refresh still retries the known CDN URL', () async {
    final original = AnimeEpisode.fromJson({
      'id': 'direct-2',
      'ordinal': 2,
      'hls_720': 'https://cdn.example/known.m3u8',
    });
    provider.fail = true;
    final fresh = await repository.refreshPlaybackEpisode(
      original,
      source: _source(original),
      releaseId: 42,
    );
    expect(identical(fresh, original), isTrue);
  });

  test(
    'source refresh preserves identity and discovers newly available episodes',
    () async {
      final fresh = await repository.refreshPlaybackSource(_source(null));
      expect(fresh, isNotNull);
      expect(fresh!.id, 'direct:42');
      expect(fresh.sourceType, 'direct');
      expect(fresh.shikimoriAnime.id, 42);
      expect(fresh.episodes.map((episode) => episode.ordinal), [1, 2]);
    },
  );
}

AnimeSource _source(AnimeEpisode? episode) => AnimeSource(
  id: 'direct:42',
  shikimoriAnime: ShikimoriAnimeDetails.fromJson({'id': 42, 'name': 'test'}),
  release: AnimeRelease.fromSnapshot({'id': 42, 'name': 'test'})
      .copyWith(episodes: episode == null ? const [] : [episode]),
  voiceover: const GenericVoiceover(
    id: 'direct',
    title: 'direct',
    subtitle: '',
    source: 'direct',
  ),
  sourceType: 'direct',
);

class _RefreshingSource implements SourceProvider {
  final requests = <String>[];
  var fail = false;

  @override
  String get id => 'direct';

  @override
  String get displayName => 'direct';

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    requests.add(sourceId);
    if (fail) throw StateError('metadata offline');
    return UnifiedSource(
      id: sourceId,
      providerId: id,
      title: 'direct',
      episodeCount: 2,
      hasDirectStreams: true,
      episodes: const [
        UnifiedEpisode(
          id: 'direct-1',
          ordinal: 1,
          title: '1',
          hls720: 'https://cdn.example/fresh-1.m3u8',
        ),
        UnifiedEpisode(
          id: 'direct-2',
          ordinal: 2,
          title: '2',
          hls720: 'https://cdn.example/fresh-2.m3u8',
          streamHeaders: {'Referer': 'https://source.example/'},
        ),
      ],
    );
  }

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => const [];

  @override
  Future<List<UnifiedSource>> search(String query) async => const [];
}
