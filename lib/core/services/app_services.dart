// Single interface for all app services.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/metadata/anilist_posters.dart';
import '../api/exceptions.dart';
import '../api/metadata/shikimori.dart';
import '../api/service_registry.dart';
import '../api/sources/anilibme.dart';
import '../api/sources/anilibria.dart';
import '../api/sources/animevost.dart';
import '../api/sources/embed/aksor_resolver.dart';
import '../api/sources/embed/alloha_resolver.dart';
import '../api/sources/embed/aniboom_resolver.dart';
import '../api/sources/embed/cdnvideohub_resolver.dart';
import '../api/sources/embed/embed_resolver.dart';
import '../api/sources/embed/kodik_resolver.dart';
import '../api/sources/embed/sibnet_resolver.dart';
import '../api/sources/hdrezka.dart';
import '../api/sources/kodik.dart';
import '../api/sources/resolved_stream.dart';
import '../api/sources/sameband.dart';
import '../api/sources/sibnet.dart';
import '../api/sources/yani.dart' as yani_src;
import '../cache/cache_service.dart';
import '../cache/persistent_cache.dart';
import '../cache/unified_cache.dart' hide CacheStats;
import '../models/anime_episode.dart';
import '../repository/unified_repository.dart';
import '../storage/service_settings_store.dart';
import '../storage/app_config_store.dart';
import '../utils/errors.dart';

/// Health result for a single service.
class ServiceHealth {
  const ServiceHealth({
    required this.id,
    required this.ok,
    this.latency,
    this.error,
  });

  final String id;
  final bool ok;
  final Duration? latency;
  final String? error;
}

/// Aggregated health of all services.
class ServicesHealth {
  const ServicesHealth({required this.metadata, required this.sources});

  final List<ServiceHealth> metadata;
  final List<ServiceHealth> sources;

  bool get allOk => metadata.every((h) => h.ok) && sources.every((h) => h.ok);
}

/// Single services interface (ChangeNotifier).
class AppServices extends ChangeNotifier {
  AppServices({
    required SharedPreferences prefs,
    AppConfigStore? config,
    List<MetadataProvider>? metadataProviders,
    List<SourceProvider>? sourceProviders,
    EmbedResolverRegistry? embedResolvers,
    this.streamResolutionTimeout = const Duration(seconds: 20),
  }) : _settings = ServiceSettingsStore(prefs, config: config),
       _metadataProvidersOverride = metadataProviders,
       _sourceProvidersOverride = sourceProviders,
       _cache = UnifiedCache(),
       _persistent = PersistentCache(prefs),
       _embedResolvers =
           embedResolvers ??
           EmbedResolverRegistry([
             KodikResolver(),
             AniboomResolver(),
             SibnetResolver(),
             CdnVideoHubResolver(),
             AksorResolver(),
             AllohaResolver(),
           ]) {
    _cache.usePersistent(_persistent);
    _rebuildRegistry();
    _settings.addListener(_onSettingsChanged);
  }

  final ServiceSettingsStore _settings;
  int _configRevision = 0;
  final UnifiedCache _cache;
  final PersistentCache _persistent;
  final EmbedResolverRegistry _embedResolvers;
  final List<MetadataProvider>? _metadataProvidersOverride;
  final List<SourceProvider>? _sourceProvidersOverride;
  final Duration streamResolutionTimeout;
  final AniListPosterService _posterFallback = AniListPosterService();

  final ApiServiceRegistry _registry = _emptyRegistry();
  late UnifiedRepository _repository;

  static ApiServiceRegistry _emptyRegistry() => ApiServiceRegistry(
    metadata: MetadataProviderRegistry.create(
      providers: const [],
      enabledIds: const {},
    ),
    sources: SourceProviderRegistry.create(
      providers: const [],
      enabledIds: const {},
    ),
  );

  // ============ public interface ============

  /// The single repository used by the whole UI layer.
  UnifiedRepository get repository => _repository;

  /// Metadata registry (all providers).
  ApiServiceRegistry get registry => _registry;

  ServiceSettingsStore get settingsStore => _settings;

  Map<String, Object?> toBackupJson() => _settings.toBackupJson();

  Future<void> restoreBackup(Map<String, dynamic> settings) async {
    final metadataIds = _registry.allMetadata
        .map((provider) => provider.id)
        .toSet();
    final sourceIds = _registry.allSources
        .map((provider) => provider.id)
        .toSet();
    final safeSettings = {
      ...settings,
      'metadataEnabled': (settings['metadataEnabled'] as List)
          .cast<String>()
          .where(metadataIds.contains)
          .toList(),
      'videoEnabled': (settings['videoEnabled'] as List)
          .cast<String>()
          .where(sourceIds.contains)
          .toList(),
      'metadataOrder': (settings['metadataOrder'] as List)
          .cast<String>()
          .where(metadataIds.contains)
          .toList(),
      'videoOrder': (settings['videoOrder'] as List)
          .cast<String>()
          .where(sourceIds.contains)
          .toList(),
    };
    await _invalidateProviderCache();
    await _settings.restoreBackup(safeSettings);
  }

  /// Currently enabled metadata providers.
  List<MetadataProvider> get enabledMetadata => _registry.enabledMetadata;

  /// All metadata providers (enabled + disabled).
  List<MetadataProvider> get allMetadata => _registry.allMetadata;

  /// Currently enabled source providers.
  List<SourceProvider> get enabledSources => _registry.enabledSources;

  /// All source providers (enabled + disabled).
  List<SourceProvider> get allSources => _registry.allSources;

  bool isMetadataEnabled(String id) => _registry.isMetadataEnabled(id);
  bool isSourceEnabled(String id) => _registry.isSourceEnabled(id);

  /// Persisted cache stats (memory + disk + image cache).
  Future<CacheStats> cacheStats() => CacheService.stats();

  /// Number of persistent API-cache entries.
  int get persistentCacheCount => _persistent.count;

  // ============ toggles ============

  /// Enable/disable a metadata provider. Persisted and reflected in the
  /// registry immediately; listeners are notified.
  Future<void> toggleMetadata(String id, bool enabled) async {
    await _invalidateProviderCache();
    await _settings.toggleMetadata(id, enabled);
  }

  /// Enable/disable a source provider. Persisted and reflected in the
  /// registry immediately; listeners are notified.
  Future<void> toggleSource(String id, bool enabled) async {
    await _invalidateProviderCache();
    await _settings.toggleSource(id, enabled);
  }

  /// Reset enabled providers and their priority to the shipped defaults.
  Future<void> resetSettings() async {
    await _invalidateProviderCache();
    await _settings.reset();
  }

  Future<void> _invalidateProviderCache() async {
    _cache.clear();
    await _persistent.clear();
  }

  Future<void> reorderMetadata(int oldIndex, int newIndex) async {
    final ids = enabledMetadata.map((provider) => provider.id).toList();
    if (oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex >= ids.length) {
      return;
    }
    ids.insert(newIndex, ids.removeAt(oldIndex));
    await _invalidateProviderCache();
    await _settings.setMetadataOrder([
      ...ids,
      ..._settings.metadataOrder.where((id) => !ids.contains(id)),
    ]);
  }

  Future<void> reorderSources(int oldIndex, int newIndex) async {
    final ids = enabledSources.map((provider) => provider.id).toList();
    if (oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex >= ids.length) {
      return;
    }
    ids.insert(newIndex, ids.removeAt(oldIndex));
    await _invalidateProviderCache();
    await _settings.setSourceOrder([
      ...ids,
      ..._settings.sourceOrder.where((id) => !ids.contains(id)),
    ]);
  }

  // ============ health ============

  /// Check the health of every registered provider with short timeouts.
  Future<ServicesHealth> healthCheck() async {
    final results = await Future.wait([
      Future.wait(_registry.allMetadata.map(_checkMetadata)),
      Future.wait(_registry.allSources.map(_checkSource)),
    ]);
    return ServicesHealth(metadata: results[0], sources: results[1]);
  }

  Future<ServiceHealth> _checkMetadata(MetadataProvider p) async {
    final stopwatch = Stopwatch()..start();
    try {
      final results = await p
          .search(query: 'Naruto', limit: 1)
          .timeout(const Duration(seconds: 8));
      if (results.isEmpty) {
        throw const ApiException('сервис не вернул проверочные данные.');
      }
      return ServiceHealth(id: p.id, ok: true, latency: stopwatch.elapsed);
    } catch (e) {
      return ServiceHealth(
        id: p.id,
        ok: false,
        latency: stopwatch.elapsed,
        error: userMessage(e),
      );
    }
  }

  Future<ServiceHealth> _checkSource(SourceProvider p) async {
    final stopwatch = Stopwatch()..start();
    try {
      final ok = p is yani_src.Yani
          ? await p.checkHealth().timeout(const Duration(seconds: 8))
          : (await p.search('Naruto').timeout(const Duration(seconds: 8)))
                .isNotEmpty;
      if (!ok) throw const ApiException('сервис не вернул проверочные данные.');
      return ServiceHealth(id: p.id, ok: true, latency: stopwatch.elapsed);
    } catch (e) {
      return ServiceHealth(
        id: p.id,
        ok: false,
        latency: stopwatch.elapsed,
        error: userMessage(e),
      );
    }
  }

  // ============ cache ============

  /// Clear every cache layer (memory, persistent disk, images).
  Future<void> clearCache() async {
    _cache.clear();
    await _persistent.clear();
    await CacheService.clear();
    notifyListeners();
  }

  /// Remove expired entries from the memory cache.
  void cleanupExpired() {
    _cache.cleanupExpired();
    notifyListeners();
  }

  // ============ stream resolution ============

  /// Resolve an episode stream URL (URL-only convenience wrapper).
  Future<String?> resolveStream(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    final stream = await resolveStreamDetailed(episode, quality: quality);
    return stream?.url;
  }

  /// Resolve an episode to a direct stream with playback headers.
  ///
  /// Order:
  /// 1. Direct HLS/MP4 URL already attached to the episode.
  /// 2. Embed resolver registered for `resolverSource` (Kodik, Aniboom, ...).
  /// 3. Source provider implementing [StreamResolvableSourceProvider]
  ///    (HDRezka and Kodik's lazy API).
  /// 4. Embed resolver matched by URL (`resolverId`/`embedUrl`).
  Future<ResolvedStream?> resolveStreamDetailed(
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
        ).timeout(streamResolutionTimeout);
        if (value == null || !value.isPlayable || value.isExpired) {
          throw const _UnplayableStream();
        }
        return value;
      }, ttl: const Duration(minutes: 10));
      // Invalidation during resolution must also prevent variant cache writes.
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
    final deadline = DateTime.now().add(streamResolutionTimeout);
    Future<ResolvedStream?> resolve(
      Future<ResolvedStream?> Function() action,
    ) => _safeResolve(action, timeout: deadline.difference(DateTime.now()));

    ResolvedStream? stream;

    // 1. Dedicated embed resolver (Kodik, Aniboom, Sibnet, CVH, Aksor).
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

    // 2. Provider-level lazy resolution (HDRezka).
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

    // 3. Match a resolver by the URL itself.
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

  /// Cache the selected stream and every quality returned with it.
  ///
  /// Kodik and HDRezka expose all quality buckets in one response. Caching
  /// each bucket separately means later quality changes are instant instead of
  /// re-running the whole resolver flow.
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

  // ============ internals ============

  void _rebuildRegistry() {
    final metadataProviders = _buildMetadataProviders();
    final sourceProviders = _buildSourceProviders();

    final enabledMetadata = _settings.getEnabledMetadata().toSet();
    final enabledSources = _settings.getEnabledSources().toSet();

    _registry.reconfigure(
      metadata: MetadataProviderRegistry.create(
        providers: metadataProviders,
        enabledIds: enabledMetadata,
      ),
      sources: SourceProviderRegistry.create(
        providers: sourceProviders,
        enabledIds: enabledSources,
      ),
    );
    _registry.metadata.setPriorityOrder(_settings.metadataOrder);
    _registry.sources.setPriorityOrder(_settings.sourceOrder);
    _repository = UnifiedRepository(
      registry: _registry,
      cache: _cache,
      streamResolverDetailed: _resolveStreamDetailed,
      posterFallback: _posterFallback,
    );
  }

  void _onSettingsChanged() {
    final revision = _settings.config?.revision ?? 0;
    if (_configRevision != revision) {
      _configRevision = revision;
      _cache.clear();
      // Cache cleanup must not turn an imported config into an async error.
      unawaited(_persistent.clear().catchError((Object _) {}));
    }
    _rebuildRegistry();
    notifyListeners();
  }

  List<MetadataProvider> _buildMetadataProviders() {
    return _metadataProvidersOverride ?? [Shikimori()];
  }

  List<SourceProvider> _buildSourceProviders() {
    return _sourceProvidersOverride ??
        [
          AniLibria(),
          yani_src.Yani(),
          Kodik(),
          HDRezka(),
          AnimeVost(),
          SameBand(),
          AnilibMe(),
          Sibnet(),
        ];
  }

  Future<ResolvedStream?> _resolveStreamDetailed(
    AnimeEpisode episode, {
    required String quality,
  }) {
    return resolveStreamDetailed(episode, quality: quality);
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    _settings.dispose();
    super.dispose();
  }
}

class _UnplayableStream implements Exception {
  const _UnplayableStream();
}
