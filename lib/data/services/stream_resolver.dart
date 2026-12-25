import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Resolves episode streams from direct URLs or registered JS providers.
///
/// Keeps resolution order, timeout handling, and quality-variant caching out of
/// the application service container, while sharing its provider registry and
/// in-memory cache. Provider-specific stream extraction stays in JavaScript.
class StreamResolver {
  StreamResolver({
    required this._registry,
    required this._cache,
    this.timeout = const Duration(seconds: 20),
  });

  final ApiServiceRegistry _registry;
  final UnifiedCache _cache;
  final Duration timeout;

  /// Resolves an episode to a direct stream with playback headers.
  ///
  /// Resolution order:
  /// 1. A usable direct HLS/MP4 URL attached to the episode, preferring quality.
  /// 2. The JavaScript source module registered for the episode's resolver.
  Future<ResolvedStream?> resolve(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    final direct = episode.directStreamForQuality(quality);
    if (direct != null) return direct;
    if (!episode.canResolve) return null;

    final resolverSource = episode.resolverSource!;
    final resolverId = episode.resolverId!;
    final cacheKey = CacheKeys.resolvedStreamDetail(
      resolverSource,
      resolverId,
      quality,
      ordinal: episode.ordinal,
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
        return value.immutableSnapshot();
      }, ttl: const Duration(minutes: 10));
      // A clear during resolution must also prevent the variant cache writes.
      if (identical(_cache.get<ResolvedStream>(cacheKey), stream)) {
        _cacheResolvedStream(
          resolverSource,
          resolverId,
          episode.ordinal,
          quality,
          stream,
        );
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
    final deadline = DateTime.now().add(timeout);

    Future<ResolvedStream?> resolve(
      Future<ResolvedStream?> Function() action,
    ) => _safeResolve(action, timeout: deadline.difference(DateTime.now()));

    final provider = _registry.getSourceProvider(resolverSource);
    if (provider is StreamResolvableSourceProvider) {
      final streamProvider = provider as StreamResolvableSourceProvider;
      return resolve(
        () => streamProvider.resolveStream(
          resolverId,
          ordinal: episode.ordinal,
          quality: quality,
        ),
      );
    }

    // Older cached releases may store the embed implementation name rather
    // than the owning Yani module. Keep compatibility by delegating only to
    // the JS module; there is deliberately no Dart embed-resolver fallback.
    if (const {'aniboom', 'cdnvideohub', 'aksor'}.contains(resolverSource)) {
      final yani = _registry.getSourceProvider('yani');
      if (yani is StreamResolvableSourceProvider) {
        final streamProvider = yani as StreamResolvableSourceProvider;
        return resolve(
          () => streamProvider.resolveStream(
            episode.embedUrl?.trim().isNotEmpty == true
                ? episode.embedUrl!.trim()
                : resolverId,
            ordinal: episode.ordinal,
            quality: quality,
          ),
        );
      }
    }
    return null;
  }

  /// Caches the selected stream and every usable quality variant it returned.
  void _cacheResolvedStream(
    String resolverSource,
    String resolverId,
    int ordinal,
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
        CacheKeys.resolvedStreamDetail(
          resolverSource,
          resolverId,
          key,
          ordinal: ordinal,
        ),
        stream,
        ttl: ttl,
      );
    }
    for (final entry in stream.variants.entries) {
      if (!entry.value.isPlayable || entry.value.isExpired) continue;
      _cache.set(
        CacheKeys.resolvedStreamDetail(
          resolverSource,
          resolverId,
          entry.key,
          ordinal: ordinal,
        ),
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
