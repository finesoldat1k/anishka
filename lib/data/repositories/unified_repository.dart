// Unified repository - the single data layer for the whole app.
//
// Orchestrates metadata providers (catalog/search/details/enrichment) and
// source providers (video playback) behind one interface. Every call is
// fault-tolerant: a dead or slow source never blocks the page, results are
// cached in memory + disk (offline-first), and transient failures are
// retried with short, bounded timeouts.

import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/mappers/anime_model_mapper.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_relation.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/data/repositories/anime_metadata_merger.dart';
import 'package:anishka/data/repositories/anime_poster_enricher.dart';
import 'package:anishka/data/repositories/anime_repository.dart';
import 'package:anishka/data/repositories/loaders/anime_metadata_loader.dart';
import 'package:anishka/data/repositories/loaders/anime_source_loader.dart';
import 'package:anishka/data/repositories/repository_request_policy.dart';
import 'package:anishka/utils/errors.dart';
import 'package:anishka/utils/normalize_title.dart';

typedef _Discovery = ({List<UnifiedSource> sources, List<String> failures});

/// TTL constants.
const _detailsTtl = Duration(minutes: 30);
const _metadataTtl = Duration(minutes: 15);
const _sourcesTtl = Duration(minutes: 15);
const _screenshotsTtl = Duration(hours: 6); // Screenshots rarely change
const _franchiseTtl = Duration(hours: 12); // Franchise relations rarely change
const _catalogTtl = Duration(minutes: 10);
const _searchTtl = Duration(minutes: 5);
const _emptyListTtl = Duration(minutes: 1);

/// Unified repository using the provider architecture.
class UnifiedRepository implements AnimeRepository, AnimeSourcePrefetcher {
  UnifiedRepository({
    required this._registry,
    required this._cache,
    this._streamResolverDetailed,
    PosterProvider? posterFallback,
  }) : _posters = AnimePosterEnricher(provider: posterFallback);

  final ApiServiceRegistry _registry;
  final UnifiedCache _cache;
  late final _mapper = AnimeModelMapper(
    sourceName: (id) => _registry.getSourceProvider(id)?.displayName,
  );
  final AnimeSourceLoader _sourceLoader = const AnimeSourceLoader();
  final AnimeMetadataLoader _metadataLoader = const AnimeMetadataLoader();
  final AnimeMetadataMerger _metadataMerger = const AnimeMetadataMerger();
  final RepositoryRequestPolicy _requests = const RepositoryRequestPolicy();
  final AnimePosterEnricher _posters;
  final Map<int, Future<AnimeWithSources?>> _animePartials = {};
  final _sourceListeners =
      <int, Set<MultiStreamController<AnimeWithSources>>>{};
  final _sourceSnapshots = <int, AnimeWithSources Function()>{};

  /// Resolves lazy streams through the callback supplied during composition.
  final Future<ResolvedStream?> Function(
    AnimeEpisode, {
    required String quality,
  })?
  _streamResolverDetailed;

  // ============ cached loaders ============

  /// Loads and caches one catalog page, sharing concurrent requests and refreshes.
  /// Empty provider responses are cached briefly; total provider failure is not.
  /// The returned page is immutable so callers cannot modify shared cache data.
  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) async {
    if (limit <= 0 || page <= 0) return const [];
    final cacheKey = CacheKeys.shikimoriPopular(
      order,
      status,
      kind,
      limit,
      page,
      query,
    );
    return _loadMetadataList<ShikimoriAnime>(
      cacheKey: cacheKey,
      refresh: refresh,
      limit: limit,
      ttl: _catalogTtl,
      load: (provider) => _metadataLoader.loadPopular(
        provider,
        limit: limit,
        page: page,
        order: order,
        status: status,
        kind: kind,
        query: query.trim(),
      ),
      prepare: (items) =>
          _posters.enrichCards(items.map(_mapper.toAnime).toList()),
    );
  }

  /// Searches enabled metadata providers in priority order and caches the result.
  ///
  /// Empty queries without filters and non-positive limits do not call providers. If every
  /// provider fails, the final error is rethrown; a successful empty response
  /// instead produces an empty list with a short cache lifetime. Concurrent
  /// callers share provider requests, poster enrichment, and an immutable result.
  Future<List<UnifiedMetadata>> search({
    required String query,
    bool refresh = false,
    int limit = 50,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty && filters.isEmpty) return const [];

    if (limit <= 0) return const [];
    final providers = _registry.enabledMetadata
        .where(
          (provider) =>
              filters.isEmpty || provider is FilteredSearchMetadataProvider,
        )
        .toList();
    if (!filters.isEmpty && providers.isEmpty) {
      throw const ApiException(
        'Для поиска с фильтрами включите Shikimori в настройках.',
      );
    }
    final cacheKey = CacheKeys.shikimoriSearch(
      trimmed,
      limit,
      filters.isEmpty ? '' : filters.cacheKey,
    );
    return _loadMetadataList<UnifiedMetadata>(
      cacheKey: cacheKey,
      refresh: refresh,
      limit: limit,
      ttl: _searchTtl,
      providers: providers,
      load: (provider) => _requests.run(
        () => !filters.isEmpty && provider is FilteredSearchMetadataProvider
            ? provider.searchFiltered(
                query: trimmed,
                limit: limit,
                filters: filters,
              )
            : provider.search(query: trimmed, limit: limit),
        attempts: 2,
        timeout: const Duration(seconds: 8),
      ),
      prepare: _posters.enrichMetadata,
    );
  }

  /// Shares catalog/search caching, provider fallback, and result preparation.
  ///
  /// The first non-empty provider response wins. A successful empty response
  /// prevents failures from other providers from becoming a page error. Limits
  /// are applied before preparation, and callers cannot mutate the cached list.
  Future<List<T>> _loadMetadataList<T>({
    required String cacheKey,
    required bool refresh,
    required int limit,
    required Duration ttl,
    required Future<List<UnifiedMetadata>> Function(MetadataProvider) load,
    required Future<List<T>> Function(List<UnifiedMetadata>) prepare,
    List<MetadataProvider>? providers,
  }) => _cache.getOrLoad<List<T>>(
    cacheKey,
    () async {
      Object? lastError;
      var receivedResponse = false;
      for (final provider in providers ?? _registry.enabledMetadata) {
        try {
          final items = await load(provider);
          receivedResponse = true;
          if (items.isEmpty) continue;
          _registry.reportMetadataSuccess(provider.id);
          final result = await prepare(items.take(limit).toList());
          return _immutableItems(result);
        } catch (error) {
          lastError = error;
          _registry.reportMetadataFailure(provider.id);
        }
      }
      if (!receivedResponse && lastError != null) throw lastError;
      return List<T>.unmodifiable(const []);
    },
    ttl: ttl,
    ttlForValue: (items) => items.isNotEmpty
        ? ttl
        : (_registry.enabledMetadata.isEmpty ? Duration.zero : _emptyListTtl),
    forceRefresh: refresh,
  );

  List<T> _immutableItems<T>(Iterable<T> items) => List<T>.unmodifiable(
    items.map((item) {
      if (item is UnifiedMetadata) return item.immutableSnapshot() as T;
      if (item is RelatedAnimeMetadata) {
        return item.immutableSnapshot() as T;
      }
      return item;
    }),
  );

  /// Search Shikimori, returning legacy [ShikimoriAnime] items for UI.
  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) async {
    final results = await search(
      query: query,
      refresh: refresh,
      filters: filters,
    );
    return results.map(_mapper.toAnime).toList();
  }

  @override
  Future<List<AnimeGenre>> getSearchGenres() =>
      _cache.getOrLoad<List<AnimeGenre>>('shikimori:search-genres', () async {
        Object? lastError;
        for (final provider
            in _registry.enabledMetadata
                .whereType<FilteredSearchMetadataProvider>()) {
          try {
            return List.unmodifiable(await _requests.run(provider.getGenres));
          } catch (error) {
            lastError = error;
          }
        }
        throw lastError ?? const ApiException('Не удалось загрузить жанры.');
      }, ttl: const Duration(days: 1));

  /// Loads base details, using [titleHint] to search fallback metadata providers.
  /// Throws when no provider can identify the requested catalog entry.
  @override
  Future<ShikimoriAnimeDetails> getShikimoriDetails(
    int id, {
    bool refresh = false,
    String? titleHint,
  }) async {
    final base = await getBaseDetails(
      id,
      refresh: refresh,
      titleHint: titleHint,
    );
    if (base == null) {
      throw Exception('Аниме не найдено: $id');
    }
    return _mapper.toDetails(base);
  }

  /// Last fully loaded result, if it is still fresh.
  @override
  AnimeWithSources? cachedAnimeWithSources(int shikimoriId) {
    final cacheKey = CacheKeys.animeWithSources(shikimoriId);
    return _cache.get<AnimeWithSources>(cacheKey);
  }

  /// Get base details from any available provider.
  ///
  /// Shikimori is preferred (has canonical shikimoriId), but if it's down,
  /// AniList, Jikan or Yani can supply title/poster/description using [titleHint].
  Future<UnifiedMetadata?> getBaseDetails(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
  }) async {
    final providers = _registry.enabledMetadata;
    if (providers.isEmpty) return null;

    // 1. Try Shikimori first (canonical ID).
    final shikimori = providers
        .where((provider) => provider.id == 'shikimori')
        .firstOrNull;
    if (shikimori != null) {
      try {
        final cacheKey = CacheKeys.shikimoriDetails(shikimoriId);
        final result = await _cache.getOrLoadPersistent<UnifiedMetadata>(
          key: cacheKey,
          loader: () async {
            final details = await _requests.run<UnifiedMetadata?>(
              () => shikimori.getDetails(shikimoriId),
              attempts: 2,
              timeout: const Duration(seconds: 8),
            );
            if (details == null) {
              throw Exception('Аниме не найдено в Shikimori: $shikimoriId');
            }
            return details.immutableSnapshot();
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>)
                  .immutableSnapshot(),
          encoder: (value) => value.toJson(),
        );
        if (result.shikimoriId > 0) {
          return await _posters.enrichDetails(
            result.copyWith(shikimoriId: shikimoriId).immutableSnapshot(),
          );
        }
      } catch (_) {
        // Fall through to other providers.
      }
    }

    // 2. Try all remaining providers in parallel using titleHint search.
    //    Shikimori IDs don't map to AniList/Jikan internal IDs, so we search by title.
    final otherProviders = providers.where((p) => p.id != 'shikimori').toList();
    if (titleHint != null && titleHint.isNotEmpty) {
      try {
        final result = await _cache.getOrLoadPersistent<UnifiedMetadata>(
          key: CacheKeys.fallbackDetails(shikimoriId),
          loader: () async {
            final result = await _metadataLoader.searchDetails(
              providers: otherProviders,
              title: titleHint,
            );
            if (result != null) {
              return result
                  .copyWith(shikimoriId: shikimoriId)
                  .immutableSnapshot();
            }
            throw Exception('Аниме не найдено: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>)
                  .immutableSnapshot(),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) {
          return result.copyWith(shikimoriId: shikimoriId).immutableSnapshot();
        }
      } catch (_) {
        // Fall through to the provider-specific lookup below.
      }
    }

    // 3. Try Yani by shikimoriId directly (Yani indexes by shikimori_id).
    final yani = providers
        .where((provider) => provider.id == 'yani')
        .firstOrNull;
    if (yani != null) {
      try {
        final cacheKey = CacheKeys.yaniDetails(shikimoriId);
        final result = await _cache.getOrLoadPersistent<UnifiedMetadata>(
          key: cacheKey,
          loader: () async {
            final byId = await yani
                .getDetails(shikimoriId)
                .timeout(const Duration(seconds: 8));
            if (byId != null && byId.title.isNotEmpty) {
              return byId
                  .copyWith(shikimoriId: shikimoriId)
                  .immutableSnapshot();
            }
            throw Exception('Аниме не найдено в Yani: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>)
                  .immutableSnapshot(),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) {
          return result.copyWith(shikimoriId: shikimoriId).immutableSnapshot();
        }
      } catch (_) {}
    }

    return null;
  }

  /// Returns screenshots from the first enabled provider with a non-empty list.
  ///
  /// Concurrent requests and refreshes share one load. Non-empty lists are
  /// cached for six hours and successful empty responses for one minute.
  /// Invalid IDs and total provider failure return an empty list without caching.
  /// Returned lists are immutable; invalidation prevents late cache writes.
  Future<List<String>> getScreenshots(
    int shikimoriId, {
    bool refresh = false,
  }) async {
    if (shikimoriId <= 0) return const [];
    return _loadOptionalMetadataList<String>(
      cacheKey: CacheKeys.shikimoriScreenshots(shikimoriId),
      providers: _registry.enabledMetadata
          .where(
            (provider) => provider.id == 'shikimori' || provider.id == 'yani',
          )
          .toList(),
      load: (provider) => provider.getScreenshots(shikimoriId),
      ttl: _screenshotsTtl,
      refresh: refresh,
    );
  }

  /// Returns at most [limit] entries matching a Shikimori franchise.
  ///
  /// Concurrent requests and refreshes share one load. Non-empty lists are
  /// cached for twelve hours and successful empty responses for one minute.
  /// Blank names, non-positive limits, and absent or failing providers return an
  /// empty list without caching it. Results cannot be mutated by callers.
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    bool refresh = false,
    int limit = 30,
  }) async {
    final trimmed = franchise.trim();
    if (trimmed.isEmpty || limit <= 0) return const [];
    return _loadOptionalMetadataList<UnifiedMetadata>(
      cacheKey: CacheKeys.shikimoriFranchise(trimmed, limit),
      providers: _registry.enabledMetadata
          .where((provider) => provider.id == 'shikimori')
          .toList(),
      load: (provider) async => (await provider.getRelatedByFranchise(
        trimmed,
        limit: limit,
      )).take(limit).toList(),
      ttl: _franchiseTtl,
      refresh: refresh,
    );
  }

  /// Loads confirmed anime-to-anime relationships from a provider that owns
  /// the canonical ID graph. Manga entries, invalid IDs, the current anime and
  /// duplicate target IDs are discarded before the result reaches the UI.
  Future<List<RelatedAnimeMetadata>> getRelatedByAnimeId(
    int shikimoriId, {
    bool refresh = false,
    int limit = 30,
  }) async {
    if (shikimoriId <= 0 || limit <= 0) return const [];
    final providers = _registry.enabledMetadata
        .whereType<RelatedMetadataProvider>()
        .where((provider) => provider.id == 'shikimori')
        .toList();
    if (providers.isEmpty) return const [];

    return _loadOptionalMetadataList<RelatedAnimeMetadata>(
      cacheKey: CacheKeys.shikimoriRelated(shikimoriId, limit),
      providers: providers,
      load: (provider) async {
        final relatedProvider = provider as RelatedMetadataProvider;
        final items = await relatedProvider.getRelatedByAnimeId(
          shikimoriId,
          limit: limit,
        );
        return _sanitizeRelatedMetadata(
          items,
          currentId: shikimoriId,
        ).take(limit).toList();
      },
      ttl: _franchiseTtl,
      refresh: refresh,
    );
  }

  /// Shares caching and bounded fallback for optional page lists.
  ///
  /// Only successful responses are cached. Total failure is propagated through
  /// the shared load before becoming an empty result for each caller, keeping
  /// failures retryable and preserving any value cached before a failed refresh.
  /// Optional content does not change the metadata providers' health order.
  Future<List<T>> _loadOptionalMetadataList<T>({
    required String cacheKey,
    required List<MetadataProvider> providers,
    required Future<List<T>> Function(MetadataProvider) load,
    required Duration ttl,
    required bool refresh,
  }) async {
    try {
      return await _cache.getOrLoad<List<T>>(
        cacheKey,
        () async {
          Object? lastError;
          var receivedResponse = false;
          for (final provider in providers) {
            try {
              final items = await _requests.run(
                () => load(provider),
                attempts: 1,
                timeout: const Duration(seconds: 6),
              );
              receivedResponse = true;
              if (items.isNotEmpty) return _immutableItems(items);
            } catch (error) {
              lastError = error;
            }
          }
          if (!receivedResponse && lastError != null) throw lastError;
          return List<T>.unmodifiable(const []);
        },
        ttl: ttl,
        ttlForValue: (items) => items.isNotEmpty
            ? ttl
            : (providers.isEmpty ? Duration.zero : _emptyListTtl),
        forceRefresh: refresh,
      );
    } catch (_) {
      return const [];
    }
  }

  // ============ enriched metadata — all providers contribute ============

  /// Enriched metadata — every enabled provider contributes all fields.
  ///
  /// Merge priority: base provider wins for identity fields (shikimoriId,
  /// title), but every other field is filled from the first provider that has
  /// it. If Shikimori is down, Jikan/Yani posters/descriptions are used.
  /// A refresh also reloads screenshots and base details when [base] is absent.
  Future<UnifiedMetadata> getEnrichedMetadata(
    int shikimoriId, {
    bool refresh = false,
    UnifiedMetadata? base,
  }) {
    final cacheKey = CacheKeys.animeMetadata(shikimoriId);
    return _cache.getOrLoadPersistent<UnifiedMetadata>(
      key: cacheKey,
      loader: () =>
          _buildEnrichedMetadata(shikimoriId, refresh: refresh, base: base),
      ttl: _metadataTtl,
      forceRefresh: refresh,
      decoder: (json) =>
          UnifiedMetadata.fromJson(json as Map<String, dynamic>)
              .immutableSnapshot(),
      encoder: (value) => value.toJson(),
    );
  }

  /// Combines base metadata, optional enrichment, and screenshots in parallel.
  Future<UnifiedMetadata> _buildEnrichedMetadata(
    int shikimoriId, {
    required bool refresh,
    UnifiedMetadata? base,
  }) async {
    base ??= await getBaseDetails(shikimoriId, refresh: refresh);
    if (base == null) {
      throw Exception('Аниме не найдено: $shikimoriId');
    }

    final providers = _registry.enabledMetadata
        .where((p) => p.id != 'shikimori')
        .toList();

    // Parallel enrichment — every provider is best-effort.
    final (enrichments, screenshots) = await (
      _metadataLoader.loadEnrichments(
        shikimoriId: shikimoriId,
        providers: providers,
      ),
      getScreenshots(shikimoriId, refresh: refresh),
    ).wait;

    return _metadataMerger.merge(
      shikimoriId: shikimoriId,
      base: base,
      enrichments: enrichments,
      screenshots: screenshots,
    );
  }

  // ============ video sources ============

  /// Finds video sources by canonical ID in provider order, sharing cache loads.
  /// Empty successes are cached briefly; failures without usable sources are
  /// rethrown without replacing cached episodes, allowing an immediate retry.
  Future<List<UnifiedSource>> findSourcesByShikimoriId(
    int shikimoriId, {
    bool refresh = false,
    String? nameHint,
  }) async => (await _discover(
    shikimoriId,
    refresh: refresh,
    nameHint: nameHint,
  )).sources;

  Future<_Discovery> _discover(
    int shikimoriId, {
    required bool refresh,
    String? nameHint,
  }) {
    final cacheKey = CacheKeys.sourcesByShikimori(shikimoriId);
    return _cache.getOrLoad<_Discovery>(
      cacheKey,
      () => _loadAllSources(shikimoriId, nameHint: nameHint, refresh: refresh),
      ttl: _sourcesTtl,
      ttlForValue: (result) => _discoveryTtl(
        result.sources.map((source) => source.providerId),
        result.failures,
      ),
      forceRefresh: refresh,
    );
  }

  // The page cache must not outlive a failed or empty provider lookup. Good
  // tracks remain cached individually, so retrying only contacts missing sites.
  Duration _discoveryTtl(Iterable<String> ids, List<String> failures) {
    if (failures.isNotEmpty) return Duration.zero;
    final found = ids.toSet();
    return _registry.enabledSources.every(
          (provider) => found.contains(provider.id),
        )
        ? _sourcesTtl
        : _emptyListTtl;
  }

  /// Starts the source lookup from the anime details page. The request is
  /// intentionally fire-and-forget at the UI boundary; failures remain
  /// retryable and never turn a metadata page into an error.
  @override
  Future<void> prefetchAnimeSources(
    int shikimoriId, {
    String? titleHint,
  }) async {
    if (shikimoriId <= 0) return;
    try {
      await findSourcesByShikimoriId(shikimoriId, nameHint: titleHint);
    } catch (_) {
      // The actual voiceover page will retry through the same repository.
    }
  }

  @override
  Stream<AnimeWithSources> sourceProgress(int shikimoriId) =>
      Stream.multi((sink) {
        final listeners = _sourceListeners.putIfAbsent(shikimoriId, () => {});
        listeners.add(sink);
        sink.onCancel = () {
          listeners.remove(sink);
          if (listeners.isEmpty) _sourceListeners.remove(shikimoriId);
        };
        // The user may open the picker after several providers have completed.
        final current = _sourceSnapshots[shikimoriId]?.call();
        if (current != null && (current.hasEpisodes || current.sourceFailures.isNotEmpty)) {
          sink.add(current);
        }
      });

  /// Supplies optional metadata to the source loader without requiring it.
  Future<_Discovery> _loadAllSources(
    int shikimoriId, {
    required bool refresh,
    String? nameHint,
  }) async {
    UnifiedMetadata? base;
    try {
      base = await getBaseDetails(shikimoriId, titleHint: nameHint);
    } catch (_) {
      // Sources may still be found by ID or by the route's title hint.
    }

    final failures = <String, String>{};
    final providers = _registry.enabledSources;
    final revision = _registry.sourceRevision;
    final ready = <String, List<UnifiedSource>>{};
    final details = base == null ? null : _mapper.toDetails(base);
    List<String> failureMessages() => List<String>.unmodifiable([
      for (final provider in providers) ?failures[provider.id],
    ]);
    AnimeWithSources snapshot() {
      final tracks = providers.expand(
        (p) => ready[p.id] ?? const <UnifiedSource>[],
      );
      return AnimeWithSources(
        shikimoriAnime: details!,
        sources: List.unmodifiable(
          _deduplicateSources(_mapper.toSources(details, tracks.toList())),
        ),
        sourceRevision: revision,
        sourceFailures: failureMessages(),
      );
    }

    final preview = snapshot;
    if (details != null) _sourceSnapshots[shikimoriId] = preview;
    bool ownsPreview() => identical(_sourceSnapshots[shikimoriId], preview);

    void publish() {
      final listeners = _sourceListeners[shikimoriId];
      if (listeners == null || !ownsPreview() || revision != _registry.sourceRevision) return;
      final partial = preview();
      for (final listener in listeners) {
        listener.add(partial);
      }
    }

    Future<List<UnifiedSource>> loadProvider(
      SourceProvider provider,
      SourceLookup lookup,
    ) async {
      final result = await _cache.getOrLoad<List<UnifiedSource>>(
        CacheKeys.providerSources(provider.id, shikimoriId),
        lookup,
        ttl: _sourcesTtl,
        ttlForValue: (items) => items.isEmpty ? _emptyListTtl : _sourcesTtl,
        forceRefresh: refresh,
      );
      if (result.isNotEmpty) {
        ready[provider.id] = result;
        publish();
      }
      return result;
    }

    try {
      final sources = await _sourceLoader.load(
        shikimoriId: shikimoriId,
        providers: providers,
        metadata: base,
        nameHint: nameHint,
        loadProvider: loadProvider,
        onFailure: (provider, error) {
          failures[provider.id] =
              '${provider.displayName}: ${userMessage(error)}';
          // When every provider fails the load still throws. Send individual
          // reasons first so the picker can identify more than the last one.
          publish();
        },
      );
      return (sources: sources, failures: failureMessages());
    } finally {
      if (ownsPreview()) _sourceSnapshots.remove(shikimoriId);
    }
  }

  // ============ unified anime with sources ============

  /// Get anime with all sources (Shikimori metadata + video sources).
  ///
  /// Paints a partial result as soon as base metadata is ready, then fills in
  /// enrichment, sources and related anime in parallel. Concurrent callers share
  /// one load, including refreshes, and each can receive the base metadata.
  /// Invalidated loads complete for existing callers without writing to cache.
  @override
  Future<AnimeWithSources> getAnimeWithSources(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  }) async {
    final cacheKey = CacheKeys.animeWithSources(shikimoriId);
    if (!refresh) {
      final cached = _cache.get<AnimeWithSources>(cacheKey);
      if (cached != null) return cached;
    }

    final result = _cache.getOrLoad<AnimeWithSources>(
      cacheKey,
      () async {
        final partial = Completer<AnimeWithSources?>();
        _animePartials[shikimoriId] = partial.future;
        try {
          return await _loadAnimeWithSources(
            shikimoriId,
            refresh: refresh,
            titleHint: titleHint,
            onPartial: partial.complete,
          );
        } finally {
          // A failed base lookup leaves no preview for waiting subscribers.
          if (!partial.isCompleted) partial.complete(null);
        }
      },
      ttl: _sourcesTtl,
      ttlForValue: (anime) => _discoveryTtl(
        anime.sources.map((source) => source.sourceType),
        anime.sourceFailures,
      ),
      forceRefresh: refresh,
    );
    final partial = _animePartials[shikimoriId];
    try {
      if (onPartial != null && partial != null) {
        // Each subscriber handles its own callback. A completed preview is also
        // delivered to callers joining while enrichment is still in progress.
        await Future.wait<void>([
          result.then<void>((_) {}),
          partial.then<void>((value) {
            if (value != null) onPartial(value);
          }),
        ]);
      }
      return await result;
    } finally {
      if (identical(_animePartials[shikimoriId], partial)) {
        _animePartials.remove(shikimoriId);
      }
    }
  }

  Future<AnimeWithSources> _loadAnimeWithSources(
    int shikimoriId, {
    required bool refresh,
    required String? titleHint,
    required void Function(AnimeWithSources partial) onPartial,
  }) async {
    // 1. Base Shikimori details first (fast UI paint).
    var baseDetails = await getBaseDetails(
      shikimoriId,
      refresh: refresh,
      titleHint: titleHint,
    );
    if (baseDetails == null) {
      throw Exception('Anime not found: $shikimoriId');
    }
    // Fallback providers may only know their internal ID; the route ID is
    // canonical for navigation and library entries.
    baseDetails = baseDetails.copyWith(shikimoriId: shikimoriId);

    onPartial(
      AnimeWithSources(
        shikimoriAnime: _mapper.toDetails(baseDetails),
        sources: const [],
        related: const [],
      ),
    );

    // 2. Parallel load: enriched metadata + sources + related.
    final revision = _registry.sourceRevision;
    final results = await Future.wait([
      getEnrichedMetadata(shikimoriId, refresh: refresh, base: baseDetails),
      _discover(shikimoriId, refresh: refresh, nameHint: baseDetails.title),
      _loadRelated(baseDetails, refresh: refresh),
    ]);
    final enriched = results[0] as UnifiedMetadata;
    final discovery = results[1] as _Discovery;
    final related = results[2] as List<ShikimoriAnime>;

    // 3. Convert enriched metadata to legacy ShikimoriAnimeDetails for UI.
    final shikimoriDetails = _mapper.toDetails(enriched);

    // 4. Build AnimeSource objects from UnifiedSources.
    final animeSources = _mapper.toSources(shikimoriDetails, discovery.sources);

    // 5. Deduplicate by voiceover.
    final deduplicated = _deduplicateSources(animeSources);

    return AnimeWithSources(
      shikimoriAnime: shikimoriDetails,
      sources: List.unmodifiable(deduplicated),
      related: List.unmodifiable(related),
      sourceFailures: discovery.failures,
      sourceRevision: revision,
    );
  }

  /// Combines confirmed relationships with same-kind franchise entries so
  /// incomplete direct relation graphs do not hide other main releases.
  /// Confirmed links keep their exact relation; franchise-only links are
  /// labelled as `часть франшизы` to distinguish the inferred association.
  Future<List<ShikimoriAnime>> _loadRelated(
    UnifiedMetadata base, {
    required bool refresh,
  }) async {
    final directProvider = _registry.enabledMetadata
        .whereType<RelatedMetadataProvider>()
        .where((provider) => provider.id == 'shikimori')
        .firstOrNull;
    if (directProvider != null) {
      final related = <int, ShikimoriAnime>{};
      final franchise = base.franchise?.trim() ?? '';
      final directRequest = getRelatedByAnimeId(
        base.shikimoriId,
        refresh: refresh,
      ).catchError((Object _) => <RelatedAnimeMetadata>[]);
      final franchiseRequest = franchise.isEmpty
          ? Future.value(const <UnifiedMetadata>[])
          : getRelatedByFranchise(
              franchise,
              refresh: refresh,
            ).catchError((Object _) => <UnifiedMetadata>[]);
      final results = await Future.wait<Object>([
        directRequest,
        franchiseRequest,
      ]);
      final directItems = results[0] as List<RelatedAnimeMetadata>;
      final franchiseItems = results[1] as List<UnifiedMetadata>;

      for (final item in directItems) {
        related[item.anime.shikimoriId] = _mapper
            .toAnime(item.anime)
            .copyWith(relationType: item.relationType);
      }

      final mainKind = base.kind?.trim().toLowerCase();
      for (final metadata in franchiseItems) {
        final id = metadata.shikimoriId;
        final kind = metadata.kind?.trim().toLowerCase();
        if (id <= 0 ||
            metadata.id != id ||
            id == base.shikimoriId ||
            metadata.title.trim().isEmpty ||
            (mainKind != null && mainKind.isNotEmpty && kind != mainKind)) {
          continue;
        }
        related.putIfAbsent(
          id,
          () => _mapper
              .toAnime(metadata)
              .copyWith(relationType: AnimeRelationType.franchise),
        );
      }

      return _sortRelated(related.values.take(30));
    }

    final franchise = base.franchise;
    if (franchise == null || franchise.isEmpty) return const [];
    try {
      final items = await getRelatedByFranchise(franchise, refresh: refresh);
      final seen = <int>{};
      final fallback = <ShikimoriAnime>[];
      for (final metadata in items) {
        final id = metadata.shikimoriId;
        if (id <= 0 ||
            id == base.shikimoriId ||
            metadata.title.trim().isEmpty ||
            !seen.add(id)) {
          continue;
        }
        fallback.add(
          _mapper
              .toAnime(metadata)
              .copyWith(relationType: AnimeRelationType.franchise),
        );
      }
      return _sortRelated(fallback);
    } catch (_) {
      return const [];
    }
  }

  List<RelatedAnimeMetadata> _sanitizeRelatedMetadata(
    Iterable<RelatedAnimeMetadata> items, {
    required int currentId,
  }) {
    final seen = <int>{};
    final result = <RelatedAnimeMetadata>[];
    for (final item in items) {
      final metadata = item.anime;
      final id = metadata.shikimoriId;
      if (id <= 0 ||
          metadata.id != id ||
          id == currentId ||
          metadata.title.trim().isEmpty ||
          !seen.add(id)) {
        continue;
      }
      result.add(item.immutableSnapshot());
    }
    return result;
  }

  List<ShikimoriAnime> _sortRelated(Iterable<ShikimoriAnime> items) {
    final result = items.toList();
    result.sort((a, b) {
      final byYear = (a.year ?? 9999).compareTo(b.year ?? 9999);
      if (byYear != 0) return byYear;
      final byRelation = (a.relationLabel ?? '').compareTo(
        b.relationLabel ?? '',
      );
      if (byRelation != 0) return byRelation;
      return a.id.compareTo(b.id);
    });
    return List.unmodifiable(result);
  }

  /// Deduplicates studios within each provider and translation, then sorts them.
  List<AnimeSource> _deduplicateSources(List<AnimeSource> sources) {
    final seen = <String>{};
    final result = <AnimeSource>[];

    for (final source in sources) {
      // Include sourceType in key so voiceovers with same name from different
      // providers are both shown (e.g., "анидуб" from anilibria vs animevost).
      final key =
          '${source.sourceType}:${normalizeTitle(source.voiceover.title)}:'
          '${source.voiceover.translation.identity}';
      if (seen.add(key)) {
        result.add(source);
      }
    }

    final priority = <String, int>{
      for (final (index, provider) in _registry.enabledSources.indexed)
        provider.id: index,
    };
    result.sort((a, b) {
      final byPriority = (priority[a.sourceType] ?? priority.length).compareTo(
        priority[b.sourceType] ?? priority.length,
      );
      if (byPriority != 0) return byPriority;
      return a.voiceover.title.compareTo(b.voiceover.title);
    });

    return result;
  }

  // ============ stream resolution ============

  /// Drop every cached quality, including the cache shared with AppServices.
  /// Retrying an expired signed URL must run the resolver again.
  void invalidateResolvedStreams(AnimeEpisode episode) {
    if (!episode.canResolve) return;
    final prefix = CacheKeys.resolvedStreamDetail(
      episode.resolverSource!,
      episode.resolverId!,
      '',
      ordinal: episode.ordinal,
    );
    _cache.invalidateWhere((key) => key.startsWith(prefix));
  }

  /// Reloads only the selected provider, preserving the current catalog details.
  /// Returns null if the provider is missing or its release has no episodes.
  @override
  Future<AnimeSource?> refreshPlaybackSource(AnimeSource source) async {
    final provider = _registry.getSourceProvider(source.sourceType);
    final fresh = await provider
        ?.getSource(source.id)
        .timeout(const Duration(seconds: 8));
    if (fresh == null || fresh.episodes.isEmpty) return null;
    final sources = _mapper.toSources(source.shikimoriAnime, [fresh]);
    return sources.isEmpty ? null : sources.first;
  }

  /// Refresh direct CDN links without searching unrelated video providers.
  @override
  Future<AnimeEpisode> refreshPlaybackEpisode(
    AnimeEpisode episode, {
    AnimeSource? source,
    required int releaseId,
  }) async {
    invalidateResolvedStreams(episode);
    if (episode.canResolve) return episode;
    try {
      if (source != null) {
        final provider = _registry.getSourceProvider(source.sourceType);
        final fresh = await provider
            ?.getSource(source.id)
            .timeout(const Duration(seconds: 8));
        if (fresh != null) {
          for (final item in fresh.episodes) {
            if (item.ordinal == episode.ordinal) return _mapper.toEpisode(item);
          }
        }
      } else {
        final fresh = await release(releaseId, refresh: true);
        return fresh.episodeByOrdinal(episode.ordinal) ?? episode;
      }
    } catch (_) {
      // A metadata outage must not prevent another attempt at the known URL.
    }
    return episode;
  }

  /// Resolve an episode to a direct stream including playback headers.
  ///
  /// Usable direct episode URLs work without an injected resolver. If all direct
  /// URLs are invalid or expired, lazy resolution can supply a fresh stream.
  /// Resolution has a bounded timeout and preserves playback headers.
  /// Invalid, expired, failed, or unresolved streams produce null.
  @override
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    final direct = episode.directStreamForQuality(quality);
    if (direct != null) return direct;
    if (!episode.canResolve) return null;

    final detailed = _streamResolverDetailed;
    if (detailed != null) {
      try {
        final stream = await detailed(
          episode,
          quality: quality,
        ).timeout(const Duration(seconds: 30));
        return stream != null && stream.isPlayable && !stream.isExpired
            ? stream.immutableSnapshot()
            : null;
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  // ============ legacy compatibility (AniLibria release flow) ============

  /// Get a single AniLibria release by its release id.
  @override
  Future<AnimeRelease> release(int id, {bool refresh = false}) async {
    final anilibria = _registry.getSourceProvider('anilibria');
    if (anilibria == null) {
      throw Exception('AniLibria source is disabled');
    }
    final source = await _requests.run(
      () => anilibria.getSource(id.toString()),
      attempts: 2,
      timeout: const Duration(seconds: 8),
    );
    if (source == null || source.episodes.isEmpty) {
      throw Exception('Release not found: $id');
    }
    return _mapper.toRelease(id, source);
  }
}
