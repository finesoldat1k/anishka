// Single interface for all app services.

import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/anilist_posters.dart';
import 'package:anishka/data/api/metadata/shikimori.dart';
import 'package:anishka/data/api/service_info.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/cache_service.dart';
import 'package:anishka/data/cache/persistent_cache.dart';
import 'package:anishka/data/cache/unified_cache.dart' hide CacheStats;
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/repositories/unified_repository.dart';
import 'package:anishka/data/services/source_modules/js_source_provider.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/data/services/source_modules/source_package.dart';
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
    SourceModuleStore? sourceModules,
    SourceModuleExecutor? sourceExecutor,
    this.streamResolutionTimeout = const Duration(seconds: 20),
  }) : _settings = ServiceSettingsStore(prefs, config: config),
       _metadataProvidersOverride = metadataProviders == null
           ? null
           : List<MetadataProvider>.unmodifiable(metadataProviders),
       _sourceProvidersOverride = sourceProviders == null
           ? null
           : List<SourceProvider>.unmodifiable(sourceProviders),
       _sourceModules = sourceModules,
       _sourceModuleManager = sourceModules == null
           ? null
           : JsSourceModuleManager(
               store: sourceModules,
               executor: sourceExecutor,
             ),
       _cache = UnifiedCache(),
       _persistent = PersistentCache(prefs) {
    _cache.usePersistent(_persistent);
    _streamResolver = StreamResolver(
      registry: _registry,
      cache: _cache,
      timeout: streamResolutionTimeout,
    );
    _rebuildRegistry();
    _sourceRevision = sourceModules?.revision ?? 0;
    sourceModules?.addListener(_onSourcesChanged);
    _settings.addListener(_onSettingsChanged);
  }

  final ServiceSettingsStore _settings;
  int _configRevision = 0;
  int _sourceRevision = 0;
  final UnifiedCache _cache;
  final PersistentCache _persistent;
  late final StreamResolver _streamResolver;
  final List<MetadataProvider>? _metadataProvidersOverride;
  final List<SourceProvider>? _sourceProvidersOverride;
  final SourceModuleStore? _sourceModules;
  final JsSourceModuleManager? _sourceModuleManager;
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

  @override
  int get sourceRevision => _registry.sourceRevision;

  /// Installed external modules. They are empty on platforms where the
  /// restricted JavaScript runtime is unavailable.
  List<SourceModule> get installedSourceModules =>
      canRunSourceModules ? _sourceModules!.installedModules : const [];

  List<SourceModule> get importedSourceModules =>
      canRunSourceModules ? _sourceModules!.importedModules : const [];

  List<SourcePackage> get sourcePackages =>
      _sourceModules?.packages ?? const [];
  List<String> get sourceWarnings => _sourceModules?.warnings ?? const [];
  String? get sourceDirectory => _sourceModules?.files.isVirtual == false
      ? _sourceModules!.directory
      : null;

  Future<void> reloadSourcePackages() async => _sourceModules?.reload();

  SourceModuleTrust sourceTrust(SourceModule module) =>
      _sourceModules?.trustStatus(module) ?? SourceModuleTrust.undecided;

  /// Bundled and imported module metadata, regardless of runtime availability.
  /// This is suitable for attribution UI; execution still uses
  /// [canRunSourceModules] as a hard gate.
  List<SourceModule> get availableSourceModules =>
      _sourceModules?.modules ?? const [];

  bool get canRunSourceModules =>
      _sourceModules != null && sourceModuleRuntimeSupported;

  /// Installs or updates one JSON package without rebuilding the application.
  Future<SourceModule> installSourceModule(String packageJson) async {
    final store = _sourceModules;
    final manager = _sourceModuleManager;
    if (store == null || manager == null || !canRunSourceModules) {
      throw UnsupportedError('js-источники недоступны на этой платформе.');
    }
    return store.installJson(packageJson);
  }

  Future<void> removeSourceModule(String id) async {
    final store = _sourceModules;
    if (store == null) return;
    await store.remove(id);
  }

  void setSourceModuleTrustPrompt(SourceModuleTrustPrompt? prompt) {
    _sourceModuleManager?.trustPrompt = prompt;
  }

  /// The number of times each video library has been selected.
  Map<String, int> get sourceUsage => _settings.sourceUsage;

  Future<void> resetSourceUsage() => _settings.setSourceUsage(const {});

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

    final enabledMetadata = metadataProviders
        .map((provider) => provider.id)
        .toSet();

    _registry.reconfigure(
      metadata: MetadataProviderRegistry.create(
        providers: metadataProviders,
        enabledIds: enabledMetadata,
      ),
      sources: _sourceRegistry(),
    );
    _repository = UnifiedRepository(
      registry: _registry,
      cache: _cache,
      streamResolverDetailed: resolveStreamDetailed,
      posterFallback: _posterFallback,
    );
  }

  SourceProviderRegistry _sourceRegistry() {
    final providers = _buildSourceProviders();
    return SourceProviderRegistry.create(
      providers: providers,
      enabledIds: providers.map((provider) => provider.id).toSet(),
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

  void _onSourcesChanged() {
    final revision = _sourceModules!.revision;
    if (_sourceRevision != revision) {
      _sourceRevision = revision;
      final changed = {
        for (final provider in allSources.whereType<JsSourceModuleProvider>())
          if (!_sourceModules.isCurrent(provider.module)) provider.id,
      };
      _cache.invalidateWhere((key) => CacheKeys.dependsOnSources(key, changed));
      _registry.reconfigure(
        metadata: _registry.metadata,
        sources: _sourceRegistry(),
      );
    }
    notifyListeners();
  }

  List<MetadataProvider> _buildMetadataProviders() {
    return _metadataProvidersOverride ?? [Shikimori()];
  }

  List<SourceProvider> _buildSourceProviders() {
    final override = _sourceProvidersOverride;
    if (override != null) return List<SourceProvider>.of(override);
    final manager = _sourceModuleManager;
    if (manager == null || !canRunSourceModules) return const [];
    return manager.store.modules
        .map(
          (module) => JsSourceModuleProvider(module: module, manager: manager),
        )
        .toList(growable: false);
  }

  @override
  void dispose() {
    _sourceModules?.removeListener(_onSourcesChanged);
    _settings.removeListener(_onSettingsChanged);
    _settings.dispose();
    super.dispose();
  }
}
