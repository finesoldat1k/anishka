// Single interface for all app services.

import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/anilist_posters.dart';
import 'package:anishka/data/api/metadata/shikimori.dart';
import 'package:anishka/data/api/service_info.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/api/sources/anilibme.dart';
import 'package:anishka/data/api/sources/anilibria.dart';
import 'package:anishka/data/api/sources/animevost.dart';
import 'package:anishka/data/api/sources/embed/aksor_resolver.dart';
import 'package:anishka/data/api/sources/embed/alloha_resolver.dart';
import 'package:anishka/data/api/sources/embed/aniboom_resolver.dart';
import 'package:anishka/data/api/sources/embed/cdnvideohub_resolver.dart';
import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/api/sources/embed/kodik_resolver.dart';
import 'package:anishka/data/api/sources/embed/sibnet_resolver.dart';
import 'package:anishka/data/api/sources/hdrezka.dart';
import 'package:anishka/data/api/sources/kodik.dart';
import 'package:anishka/data/api/sources/sameband.dart';
import 'package:anishka/data/api/sources/sibnet.dart';
import 'package:anishka/data/api/sources/yani.dart' as yani_src;
import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart' hide CacheStats;
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:anishka/data/services/source_preferences.dart';
import 'package:anishka/data/services/stream_resolver.dart';
import 'package:anishka/data/storage/app_config_store.dart';
import 'package:anishka/data/storage/service_settings_store.dart';
import 'package:anishka/utils/errors.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
class AppServices extends ChangeNotifier implements SourcePreferences {
  AppServices({
    required SharedPreferences prefs,
    AppConfigStore? config,
    List<MetadataProvider>? metadataProviders,
    List<SourceProvider>? sourceProviders,
    EmbedResolverRegistry? embedResolvers,
    this.streamResolutionTimeout = const Duration(seconds: 20),
  }) : _settings = ServiceSettingsStore(prefs, config: config),
       _metadataProvidersOverride = metadataProviders == null
           ? null
           : List<MetadataProvider>.unmodifiable(metadataProviders),
       _sourceProvidersOverride = sourceProviders == null
           ? null
           : List<SourceProvider>.unmodifiable(sourceProviders),
       _cache = UnifiedCache(),
       _persistent = PersistentCache(prefs) {
    _cache.usePersistent(_persistent);
    _streamResolver = StreamResolver(
      registry: _registry,
      cache: _cache,
      embedResolvers:
          embedResolvers ??
          EmbedResolverRegistry([
            KodikResolver(),
            AniboomResolver(),
            SibnetResolver(),
            CdnVideoHubResolver(),
            AksorResolver(),
            AllohaResolver(),
          ]),
      timeout: streamResolutionTimeout,
    );
    _rebuildRegistry();
    _settings.addListener(_onSettingsChanged);
  }

  final ServiceSettingsStore _settings;
  int _configRevision = 0;
  final UnifiedCache _cache;
  final PersistentCache _persistent;
  late final StreamResolver _streamResolver;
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
    // Own usage counts before asynchronous cache invalidation yields control.
    final usage = settings['videoUsage'];
    final snapshot = <String, dynamic>{
      ...settings,
      if (usage is Map) 'videoUsage': Map<Object?, Object?>.unmodifiable(usage),
    };
    await _invalidateProviderCache();
    await _settings.restoreBackup(snapshot);
  }

  /// Currently enabled metadata providers.
  List<MetadataProvider> get enabledMetadata => _registry.enabledMetadata;

  /// All metadata providers (enabled + disabled).
  List<MetadataProvider> get allMetadata => _registry.allMetadata;

  /// Currently enabled source providers.
  List<SourceProvider> get enabledSources => _registry.enabledSources;

  /// All source providers (enabled + disabled).
  List<SourceProvider> get allSources => _registry.allSources;

  /// The number of times each video library has been selected.
  Map<String, int> get sourceUsage => _settings.sourceUsage;

  /// Library preference affects presentation, without excluding any provider.
  @override
  List<String> get preferredSourceOrder {
    final ids = enabledSources.map((provider) => provider.id).toList();
    final fallback = {for (final (index, id) in ids.indexed) id: index};
    final usage = sourceUsage;
    return ids..sort((a, b) {
      final frequency = (usage[b] ?? 0).compareTo(usage[a] ?? 0);
      return frequency != 0 ? frequency : fallback[a]!.compareTo(fallback[b]!);
    });
  }

  @override
  Future<void> recordSourceSelection(String id) =>
      _registry.getSourceProvider(id) == null
      ? Future.value()
      : _settings.recordSourceSelection(id);

  bool isMetadataEnabled(String id) => _registry.isMetadataEnabled(id);
  bool isSourceEnabled(String id) => _registry.isSourceEnabled(id);

  /// Persisted cache stats (memory + disk + image cache).
  Future<CacheStats> cacheStats() => CacheService.stats();

  /// Number of persistent API-cache entries.
  int get persistentCacheCount => _persistent.count;

  /// Reset source preferences to the shipped defaults.
  Future<void> resetSettings() async {
    await _invalidateProviderCache();
    await _settings.reset();
  }

  Future<void> _invalidateProviderCache() async {
    _cache.clear();
    await _persistent.clear();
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
      final ok = p is ServiceHealthCheck
          ? await (p as ServiceHealthCheck).checkHealth().timeout(
              const Duration(seconds: 8),
            )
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

  /// Resolve an episode to a direct stream with playback headers.
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) => _streamResolver.resolve(episode, quality: quality);

  // ============ internals ============

  void _rebuildRegistry() {
    final metadataProviders = _buildMetadataProviders();
    final sourceProviders = _buildSourceProviders();

    final enabledMetadata = metadataProviders
        .map((provider) => provider.id)
        .toSet();
    final enabledSources = sourceProviders
        .map((provider) => provider.id)
        .toSet();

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
    _repository = UnifiedRepository(
      registry: _registry,
      cache: _cache,
      streamResolverDetailed: resolveStreamDetailed,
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
      _rebuildRegistry();
    }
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

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    _settings.dispose();
    super.dispose();
  }
}
