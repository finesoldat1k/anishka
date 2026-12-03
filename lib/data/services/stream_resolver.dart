import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/api/sources/embed/aksor_resolver.dart';
import 'package:anishka/data/api/sources/embed/alloha_resolver.dart';
import 'package:anishka/data/api/sources/embed/aniboom_resolver.dart';
import 'package:anishka/data/api/sources/embed/cdnvideohub_resolver.dart';
import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/api/sources/embed/kodik_resolver.dart';
import 'package:anishka/data/api/sources/embed/sibnet_resolver.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Resolves episode streams from direct URLs, providers, or embed players.
///
/// Keeps resolution order, timeout handling, and quality-variant caching out of
/// the application service container, while sharing its provider registry and
/// in-memory cache.
class StreamResolver {
  StreamResolver({
    required this._registry,
    required this._cache,
    EmbedResolverRegistry? embedResolvers,
    this.timeout = const Duration(seconds: 20),
  }) : _embedResolvers =
           embedResolvers ??
           EmbedResolverRegistry([
             KodikResolver(),
             AniboomResolver(),
             SibnetResolver(),
             CdnVideoHubResolver(),
             AksorResolver(),
             AllohaResolver(),
           ]);

  final ApiServiceRegistry _registry;
  final UnifiedCache _cache;
  final EmbedResolverRegistry _embedResolvers;
  final Duration timeout;

  /// Resolves an episode to a direct stream with playback headers.
  ///
  /// Resolution order:
  /// 1. A direct HLS/MP4 URL attached to the episode.
  /// 2. A resolver registered for the episode's resolver source.
  /// 3. A source provider implementing [StreamResolvableSourceProvider].
  /// 4. An embed resolver matched by the resolver or embed URL.
  Future<ResolvedStream?> resolve(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    final direct = episode.hlsForQuality(quality) ?? episode.streamUrl;
    if (direct != null && direct.isNotEmpty) {
      final stream = ResolvedStream(
        url: direct,
        headers: episode.streamHeaders,
        kind: StreamKind.fromUrl(direct),
      );
      return stream.isPlayable && !stream.isExpired ? stream : null;
    }
    if (!episode.canResolve) return null;

    final resolverSource = episode.resolverSource!;
    final resolverId = episode.resolverId!;
    final cacheKey = CacheKeys.resolvedStreamDetail(
      resolverSource,
      resolverId,
      quality,
    );
    final cached = _cache.get<ResolvedStream>(cacheKey);
    if (cached != null && cached.isPlayable && !cached.isExpired) return cached;
    if (cached != null) _cache.invalidate(cacheKey);

    try {
      final stream = await _cache.getOrLoad<ResolvedStream>(cacheKey, () async {
        final value = await _resolveUncached(
          episode,
          quality: quality,
        ).timeout(timeout);
        if (value == null || !value.isPlayable || value.isExpired) {
          throw const _UnplayableStream();
        }
        return value;
      }, ttl: const Duration(minutes: 10));
      // A clear during resolution must also prevent the variant cache writes.
      if (identical(_cache.get<ResolvedStream>(cacheKey), stream)) {
        _cacheResolvedStream(resolverSource, resolverId, quality, stream);
      }
      return stream;
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedStream?> _resolveUncached(
    AnimeEpisode episode, {
    required String quality,
  }) async {
    final resolverSource = episode.resolverSource!;
    final resolverId = episode.resolverId!;
    final embedUrl = episode.embedUrl?.trim() ?? '';
    final deadline = DateTime.now().add(timeout);

    Future<ResolvedStream?> resolve(
      Future<ResolvedStream?> Function() action,
    ) => _safeResolve(action, timeout: deadline.difference(DateTime.now()));

    ResolvedStream? stream;

    final embedResolver = _embedResolvers.byId(resolverSource);
    if (embedResolver != null) {
      stream = await resolve(
        () => embedResolver.resolve(resolverId, quality: quality),
      );
      if (stream == null && embedUrl.isNotEmpty && embedUrl != resolverId) {
        stream = await resolve(
          () => embedResolver.resolve(embedUrl, quality: quality),
        );
      }
    }

    if (stream == null) {
      final provider = _registry.getSourceProvider(resolverSource);
      if (provider is StreamResolvableSourceProvider) {
        stream = await resolve(
          () => (provider as StreamResolvableSourceProvider).resolveStream(
            resolverId,
            ordinal: episode.ordinal,
            quality: quality,
          ),
        );
      }
    }

    if (stream == null &&
        _embedResolvers.findFor(resolverId)?.id != embedResolver?.id) {
      stream = await resolve(
        () => _embedResolvers.resolve(resolverId, quality: quality),
      );
    }
    if (stream == null &&
        embedUrl.isNotEmpty &&
        embedUrl != resolverId &&
        _embedResolvers.findFor(embedUrl)?.id != embedResolver?.id) {
      stream = await resolve(
        () => _embedResolvers.resolve(embedUrl, quality: quality),
      );
    }

    return stream;
  }

  /// Caches the selected stream and every usable quality variant it returned.
  void _cacheResolvedStream(
    String resolverSource,
    String resolverId,
    String requestedQuality,
    ResolvedStream stream,
  ) {
    const ttl = Duration(minutes: 10);
    final keys = <String>{
      requestedQuality,
      if (stream.quality != null) stream.quality!,
    };
    for (final key in keys) {
      _cache.set(
        CacheKeys.resolvedStreamDetail(resolverSource, resolverId, key),
        stream,
        ttl: ttl,
      );
    }
    for (final entry in stream.variants.entries) {
      if (!entry.value.isPlayable || entry.value.isExpired) continue;
      _cache.set(
        CacheKeys.resolvedStreamDetail(resolverSource, resolverId, entry.key),
        entry.value,
        ttl: ttl,
      );
    }
  }

  Future<ResolvedStream?> _safeResolve(
    Future<ResolvedStream?> Function() action, {
    required Duration timeout,
  }) async {
    if (timeout <= Duration.zero) return null;
    try {
      final stream = await action().timeout(timeout);
      return stream != null && stream.isPlayable && !stream.isExpired
          ? stream
          : null;
    } catch (_) {
      return null;
    }
  }
}

class _UnplayableStream implements Exception {
  const _UnplayableStream();
}
