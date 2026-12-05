import 'dart:async';

import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/stream_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const stream = ResolvedStream(
    url: 'https://cdn.example/720.m3u8',
    quality: '720',
    headers: {'Referer': 'https://player.example/'},
  );

  test(
    'injected resolver takes priority and receives requested quality',
    () async {
      final embed = _EmbedResolver(
        id: 'source',
        resolve: (_, _) async => stream,
      );
      final provider = _SourceProvider();
      final resolver = _resolver(embeds: [embed], providers: [provider]);

      final result = await resolver.resolve(_episode(), quality: '720');
      expect(result?.url, stream.url);
      expect(result, isNot(same(stream)));
      expect(() => result!.headers.clear(), throwsUnsupportedError);
      expect(embed.requests, [('episode-1', '720')]);
      expect(provider.requests, isEmpty);
    },
  );

  test('failed embed attempts fall back to the provider capability', () async {
    final embed = _EmbedResolver(
      id: 'source',
      resolve: (_, _) async => throw StateError('unavailable'),
    );
    final provider = _SourceProvider()..stream = stream;
    final resolver = _resolver(embeds: [embed], providers: [provider]);

    expect(
      (await resolver.resolve(_episode(), quality: '720'))?.url,
      stream.url,
    );
    expect(embed.requests, [
      ('episode-1', '720'),
      ('https://player.example/watch/1', '720'),
    ]);
    expect(provider.requests, [('episode-1', 3, '720')]);
  });

  test(
    'invalid provider streams fall back to an injected URL resolver',
    () async {
      final embed = _EmbedResolver(
        id: 'player',
        resolve: (_, _) async => stream,
        matches: (url) => url.startsWith('https://player.example/'),
      );
      final provider = _SourceProvider()
        ..stream = const ResolvedStream(url: '<html>blocked</html>');
      final resolver = _resolver(embeds: [embed], providers: [provider]);

      expect(
        (await resolver.resolve(_episode(), quality: '720'))?.url,
        stream.url,
      );
      expect(provider.requests, [('episode-1', 3, '720')]);
      expect(embed.requests, [('https://player.example/watch/1', '720')]);
    },
  );

  test(
    'direct streams preserve headers and bypass injected resolvers',
    () async {
      final embed = _EmbedResolver(id: 'source', resolve: (_, _) async => null);
      final provider = _SourceProvider();
      final resolver = _resolver(embeds: [embed], providers: [provider]);
      final episode = _episode().copyWith(
        hls1080: 'https://cdn.example/1080.m3u8',
        hls720: stream.url,
        streamHeaders: stream.headers,
      );

      final result = await resolver.resolve(episode, quality: '720');

      expect(result?.url, stream.url);
      expect(result?.headers, stream.headers);
      expect(result?.kind, StreamKind.hls);
      expect(embed.requests, isEmpty);
      expect(provider.requests, isEmpty);
    },
  );

  for (final unusable in [
    '<html>unavailable</html>',
    'https://cdn.example/expired.m3u8?expires=1000000000',
  ]) {
    test(
      'an unusable direct URL falls back to another quality: $unusable',
      () async {
        final provider = _SourceProvider();
        final resolver = _resolver(providers: [provider]);
        final episode = _episode().copyWith(
          hls1080: unusable,
          hls720: stream.url,
          streamHeaders: stream.headers,
        );

        for (final quality in ['auto', '1080']) {
          final result = await resolver.resolve(episode, quality: quality);
          expect(result?.url, stream.url);
          expect(result?.quality, '720');
          expect(result?.headers, stream.headers);
          expect(result?.kind, StreamKind.hls);
        }
        expect(provider.requests, isEmpty);
      },
    );

    test('an unusable direct URL allows fresh resolution: $unusable', () async {
      final provider = _SourceProvider()..stream = stream;
      final resolver = _resolver(providers: [provider]);
      final episode = _episode().copyWith(hls720: unusable);

      final result = await resolver.resolve(episode, quality: '720');
      expect(result?.url, stream.url);
      expect(result?.headers, stream.headers);
      expect(provider.requests, [('episode-1', 3, '720')]);

      expect(await resolver.resolve(episode, quality: '720'), same(result));
      expect(provider.requests, hasLength(1));
    });
  }

  test('cache clear during resolution prevents late variant writes', () async {
    final gate = Completer<ResolvedStream?>();
    final embed = _EmbedResolver(id: 'source', resolve: (_, _) => gate.future);
    final cache = UnifiedCache();
    final resolver = _resolver(embeds: [embed], cache: cache);
    const resolved = ResolvedStream(
      url: 'https://cdn.example/1080.m3u8',
      quality: '1080',
      variants: {'720': stream},
    );

    final pending = resolver.resolve(_episode());
    cache.clear();
    gate.complete(resolved);

    expect((await pending)?.url, resolved.url);
    for (final quality in ['auto', '1080', '720']) {
      expect(
        cache.get<ResolvedStream>(
          CacheKeys.resolvedStreamDetail(
            'source',
            'episode-1',
            quality,
            ordinal: 3,
          ),
        ),
        isNull,
        reason: quality,
      );
    }
  });

  test(
    'provider stream collections cannot mutate cached resolutions',
    () async {
      final headers = {'Referer': 'https://cdn.example/before'};
      final subtitleHeaders = {'Authorization': 'before'};
      final subtitles = [
        SubtitleSource(
          url: 'https://cdn.example/subtitles.vtt',
          title: 'Субтитры',
          headers: subtitleHeaders,
        ),
      ];
      final variantHeaders = {'Origin': 'https://cdn.example/before'};
      final variants = <String, ResolvedStream>{
        '720': ResolvedStream(
          url: 'https://cdn.example/720.m3u8',
          quality: '720',
          headers: variantHeaders,
        ),
      };
      final supplied = ResolvedStream(
        url: 'https://cdn.example/1080.m3u8',
        quality: '1080',
        headers: headers,
        variants: variants,
        subtitles: subtitles,
      );
      final embed = _EmbedResolver(
        id: 'source',
        resolve: (_, _) async => supplied,
      );
      final resolver = _resolver(embeds: [embed]);

      final first = await resolver.resolve(_episode());
      headers['Referer'] = 'https://cdn.example/after';
      subtitleHeaders['Authorization'] = 'after';
      variantHeaders['Origin'] = 'https://cdn.example/after';
      subtitles.clear();
      variants.clear();

      expect(first?.headers['Referer'], 'https://cdn.example/before');
      expect(first?.subtitles.single.headers['Authorization'], 'before');
      expect(
        first?.variants['720']?.headers['Origin'],
        'https://cdn.example/before',
      );
      expect(() => first!.headers.clear(), throwsUnsupportedError);
      expect(() => first!.variants.clear(), throwsUnsupportedError);
      expect(() => first!.subtitles.clear(), throwsUnsupportedError);
      expect(
        () => first!.subtitles.single.headers.clear(),
        throwsUnsupportedError,
      );
      expect(
        () => first!.variants['720']!.headers.clear(),
        throwsUnsupportedError,
      );

      final cached = await resolver.resolve(_episode());
      expect(cached?.headers['Referer'], 'https://cdn.example/before');
      expect(embed.requests, hasLength(1));
    },
  );

  test('resolver cache separates episodes reusing one resolver ID', () async {
    final provider = _SourceProvider()
      ..ordinalStreams = {
        3: const ResolvedStream(
          url: 'https://cdn.example/episode-3.m3u8',
          quality: '720',
        ),
        4: const ResolvedStream(
          url: 'https://cdn.example/episode-4.m3u8',
          quality: '720',
        ),
      };
    final resolver = _resolver(providers: [provider]);
    final episode3 = _episode();
    final episode4 = AnimeEpisode.fromJson({
      'id': 'source:2',
      'ordinal': 4,
      'resolver_source': 'source',
      'resolver_id': 'episode-1',
      'embed_url': 'https://player.example/watch/1',
    });

    final first = await resolver.resolve(episode3, quality: '720');
    final second = await resolver.resolve(episode4, quality: '720');

    expect(first?.url, 'https://cdn.example/episode-3.m3u8');
    expect(second?.url, 'https://cdn.example/episode-4.m3u8');
    expect(provider.requests, [
      ('episode-1', 3, '720'),
      ('episode-1', 4, '720'),
    ]);
  });
}

AnimeEpisode _episode() => AnimeEpisode.fromJson({
  'id': 'source:1',
  'ordinal': 3,
  'resolver_source': 'source',
  'resolver_id': 'episode-1',
  'embed_url': 'https://player.example/watch/1',
});

StreamResolver _resolver({
  List<EmbedResolver> embeds = const [],
  List<SourceProvider> providers = const [],
  UnifiedCache? cache,
}) => StreamResolver(
  registry: ApiServiceRegistry(
    metadata: MetadataProviderRegistry.create(
      providers: const [],
      enabledIds: const {},
    ),
    sources: SourceProviderRegistry.create(
      providers: providers,
      enabledIds: providers.map((provider) => provider.id).toSet(),
    ),
  ),
  cache: cache ?? UnifiedCache(),
  embedResolvers: EmbedResolverRegistry(embeds),
);

class _EmbedResolver implements EmbedResolver {
  _EmbedResolver({
    required this.id,
    required this._resolve,
    bool Function(String)? matches,
  }) : _matches = matches ?? ((_) => false);

  @override
  final String id;
  final Future<ResolvedStream?> Function(String, String) _resolve;
  final bool Function(String) _matches;
  final requests = <(String, String)>[];

  @override
  bool canResolve(String url) => _matches(url);

  @override
  Future<ResolvedStream?> resolve(String url, {String quality = 'auto'}) {
    requests.add((url, quality));
    return _resolve(url, quality);
  }
}

class _SourceProvider
    implements SourceProvider, StreamResolvableSourceProvider {
  ResolvedStream? stream;
  Map<int, ResolvedStream> ordinalStreams = const {};
  final requests = <(String, int?, String)>[];

  @override
  String get id => 'source';

  @override
  String get displayName => id;

  @override
  Future<ResolvedStream?> resolveStream(
    String sourceId, {
    int? ordinal,
    String quality = 'auto',
  }) async {
    requests.add((sourceId, ordinal, quality));
    return ordinal == null ? stream : ordinalStreams[ordinal] ?? stream;
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async => null;

  @override
  Future<List<UnifiedSource>> search(String query) async => const [];

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => const [];
}
