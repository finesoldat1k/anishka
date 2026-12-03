// Unified repository - the single data layer for the whole app.
//
// Orchestrates metadata providers (catalog/search/details/enrichment) and
// source providers (video playback) behind one interface. Every call is
// fault-tolerant: a dead or slow source never blocks the page, results are
// cached in memory + disk (offline-first), and transient failures are
// retried with short, bounded timeouts.

import 'dart:async';

import 'package:anishka/data/api/metadata/poster_provider.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/mappers/anime_model_mapper.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_franchise.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_metadata_merger.dart';
import 'package:anishka/data/repositories/anime_poster_enricher.dart';
import 'package:anishka/data/repositories/anime_repository.dart';
import 'package:anishka/data/repositories/loaders/anime_metadata_loader.dart';
import 'package:anishka/data/repositories/loaders/anime_source_loader.dart';
import 'package:anishka/data/repositories/repository_request_policy.dart';
import 'package:anishka/utils/normalize_title.dart';

/// TTL constants.
const _detailsTtl = Duration(minutes: 30);
const _metadataTtl = Duration(minutes: 15);
const _sourcesTtl = Duration(minutes: 15);
const _animeWithSourcesTtl = Duration(minutes: 15);
const _screenshotsTtl = Duration(hours: 6); // Screenshots rarely change
const _franchiseTtl = Duration(hours: 12); // Franchise relations rarely change

/// Unified repository using the provider architecture.
class UnifiedRepository implements AnimeRepository {
  UnifiedRepository({
    required this._registry,
    required this._cache,
    this._streamResolver,
    this._streamResolverDetailed,
    PosterProvider? posterFallback,
  }) : _posters = AnimePosterEnricher(provider: posterFallback);

  final ApiServiceRegistry _registry;
  final UnifiedCache _cache;
  final AnimeModelMapper _mapper = const AnimeModelMapper();
  final AnimeSourceLoader _sourceLoader = const AnimeSourceLoader();
  final AnimeMetadataLoader _metadataLoader = const AnimeMetadataLoader();
  final AnimeMetadataMerger _metadataMerger = const AnimeMetadataMerger();
  final RepositoryRequestPolicy _requests = const RepositoryRequestPolicy();
  final AnimePosterEnricher _posters;

  /// Resolve an episode stream URL (injected by [AppServices]).
  final Future<String?> Function(AnimeEpisode, {required String quality})?
  _streamResolver;

  /// Resolve an episode stream with playback headers (injected by [AppServices]).
  final Future<ResolvedStream?> Function(
    AnimeEpisode, {
    required String quality,
  })?
  _streamResolverDetailed;

  // ============ cached loaders ============

  /// Get cached popular/ongoing list if fresh, otherwise load and cache.
  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  }) async {
    if (limit <= 0 || page <= 0) return const [];
    final cacheKey = CacheKeys.shikimoriPopular(
      order,
      status,
      kind,
      limit,
      page,
    );
    if (!refresh && _cache.hasFresh(cacheKey)) {
      final cached = _cache.get<List<ShikimoriAnime>>(cacheKey);
      if (cached != null) {
        return cached.take(limit).toList();
      }
    }

    final providers = _registry.enabledMetadata;
    if (providers.isEmpty) return const [];
    Object? lastError;
    var receivedResponse = false;

    // Try providers in priority order (sequential, not parallel)
    for (final provider in providers) {
      try {
        final items = await _metadataLoader.loadPopular(
          provider,
          limit: limit,
          page: page,
          order: order,
          status: status,
          kind: kind,
        );
        final list = items.map(_mapper.toAnime).toList();
        receivedResponse = true;
        if (list.isNotEmpty) {
          _registry.reportMetadataSuccess(provider.id);
          final enriched = await _posters.enrichCards(
            list.take(limit).toList(),
          );
          _cache.set(cacheKey, enriched, ttl: const Duration(minutes: 10));
          return enriched;
        }
      } catch (e) {
        lastError = e;
        _registry.reportMetadataFailure(provider.id);
        continue;
      }
    }
    if (!receivedResponse && lastError != null) throw lastError;
    if (receivedResponse) {
      _cache.set(cacheKey, <ShikimoriAnime>[], ttl: const Duration(minutes: 1));
    }
    return const [];
  }

  Future<List<UnifiedMetadata>> search({
    required String query,
    bool refresh = false,
    int limit = 50,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    if (limit <= 0) return const [];
    final cacheKey = CacheKeys.shikimoriSearch(trimmed, limit);
    if (!refresh && _cache.hasFresh(cacheKey)) {
      final cached = _cache.get<List<UnifiedMetadata>>(cacheKey);
      if (cached != null) {
        return cached.take(limit).toList();
      }
    }

    final providers = _registry.enabledMetadata;
    if (providers.isEmpty) return const [];
    Object? lastError;
    var receivedResponse = false;

    // Try providers in priority order. First successful provider wins.
    for (final provider in providers) {
      try {
        final list = await _requests.run<List<UnifiedMetadata>>(
          () => provider.search(query: trimmed, limit: limit),
          attempts: 2,
          timeout: const Duration(seconds: 8),
        );
        receivedResponse = true;
        if (list.isNotEmpty) {
          _registry.reportMetadataSuccess(provider.id);
          final enriched = await _posters.enrichMetadata(
            list.take(limit).toList(),
          );
          _cache.set(cacheKey, enriched, ttl: const Duration(minutes: 5));
          return enriched;
        }
      } catch (e) {
        lastError = e;
        _registry.reportMetadataFailure(provider.id);
        continue;
      }
    }
    if (!receivedResponse && lastError != null) throw lastError;
    if (receivedResponse) {
      _cache.set(
        cacheKey,
        <UnifiedMetadata>[],
        ttl: const Duration(minutes: 1),
      );
    }
    return const [];
  }

  /// Search Shikimori, returning legacy [ShikimoriAnime] items for UI.
  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
  }) async {
    final results = await search(query: query, refresh: refresh);
    return results.map(_mapper.toAnime).toList();
  }

  /// Base details — try Shikimori first, then AniList/Jikan/Yani fallback.
  /// [titleHint] is used when Shikimori is down to search fallback providers.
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

  /// Enriched details — all providers contribute all fields.
  Future<ShikimoriAnimeDetails> getAnimeDetails(
    int id, {
    bool refresh = false,
  }) async {
    final enriched = await getEnrichedMetadata(id, refresh: refresh);
    return _mapper.toDetails(enriched);
  }

  /// Last fully loaded result, if it is still fresh.
  @override
  AnimeWithSources? cachedAnimeWithSources(int shikimoriId) {
    final cacheKey = CacheKeys.animeWithSources(shikimoriId);
    if (!_cache.hasFresh(cacheKey)) return null;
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
            return details;
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>),
          encoder: (value) => value.toJson(),
        );
        if (result.shikimoriId > 0) {
          return await _posters.enrichDetails(
            result.copyWith(shikimoriId: shikimoriId),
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
              return result.copyWith(shikimoriId: shikimoriId);
            }
            throw Exception('Аниме не найдено: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) {
          return result.copyWith(shikimoriId: shikimoriId);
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
              return byId.copyWith(shikimoriId: shikimoriId);
            }
            throw Exception('Аниме не найдено в Yani: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) {
          return result.copyWith(shikimoriId: shikimoriId);
        }
      } catch (_) {}
    }

    return null;
  }

  Future<List<String>> getScreenshots(
    int shikimoriId, {
    bool refresh = false,
  }) async {
    // Check cache first
    final cacheKey = CacheKeys.shikimoriScreenshots(shikimoriId);
    if (!refresh) {
      final cached = _cache.get<List<String>>(cacheKey);
      if (cached != null && cached.isNotEmpty) return cached;
    }

    // Only try providers that actually support screenshots (Shikimori, Yani)
    final screenshotProviders = _registry.enabledMetadata
        .where((p) => p.id == 'shikimori' || p.id == 'yani')
        .toList();

    if (screenshotProviders.isEmpty) return const [];

    // Try providers in priority order (sequential, but only 2 providers max)
    for (final provider in screenshotProviders) {
      try {
        final list = await _requests.run<List<String>>(
          () => provider.getScreenshots(shikimoriId),
          attempts: 1, // Reduced attempts for screenshots
          timeout: const Duration(seconds: 6), // Reduced timeout
        );
        if (list.isNotEmpty) {
          _cache.set(cacheKey, list, ttl: _screenshotsTtl);
          return list;
        }
      } catch (_) {
        continue;
      }
    }
    return const [];
  }

  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    bool refresh = false,
    int limit = 30,
  }) async {
    // Check cache first
    final cacheKey = CacheKeys.shikimoriFranchise(franchise, limit);
    if (!refresh) {
      final cached = _cache.get<List<UnifiedMetadata>>(cacheKey);
      if (cached != null && cached.isNotEmpty) return cached;
    }

    // Only Shikimori implements getRelatedByFranchise
    final shikimori = _registry.enabledMetadata
        .where((provider) => provider.id == 'shikimori')
        .firstOrNull;
    if (shikimori == null) return const [];

    try {
      final items = await _requests.run<List<UnifiedMetadata>>(
        () => shikimori.getRelatedByFranchise(franchise, limit: limit),
        attempts: 1,
        timeout: const Duration(seconds: 6),
      );
      if (items.isNotEmpty) {
        _cache.set(cacheKey, items, ttl: _franchiseTtl);
        return items;
      }
    } catch (_) {
      // Fall through
    }
    return const [];
  }

  // ============ enriched metadata — all providers contribute ============

  /// Enriched metadata — every enabled provider contributes all fields.
  ///
  /// Merge priority: base provider wins for identity fields (shikimoriId,
  /// title), but every other field is filled from the first provider that has
  /// it. If Shikimori is down, Jikan/Yani posters/descriptions are used.
  Future<UnifiedMetadata> getEnrichedMetadata(
    int shikimoriId, {
    bool refresh = false,
    UnifiedMetadata? base,
  }) async {
    final cacheKey = CacheKeys.animeMetadata(shikimoriId);
    return _cache.getOrLoadPersistent<UnifiedMetadata>(
      key: cacheKey,
      loader: () => _buildEnrichedMetadata(shikimoriId, base: base),
      ttl: _metadataTtl,
      forceRefresh: refresh,
      decoder: (json) => UnifiedMetadata.fromJson(json as Map<String, dynamic>),
      encoder: (value) => value.toJson(),
    );
  }

  Future<UnifiedMetadata> _buildEnrichedMetadata(
    int shikimoriId, {
    UnifiedMetadata? base,
  }) async {
    base ??= await getBaseDetails(shikimoriId);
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
      getScreenshots(shikimoriId),
    ).wait;

    return _metadataMerger.merge(
      shikimoriId: shikimoriId,
      base: base,
      enrichments: enrichments,
      screenshots: screenshots,
    );
  }

  // ============ video sources ============

  /// Find video sources by Shikimori ID, ordered by priority.
  Future<List<UnifiedSource>> findSourcesByShikimoriId(
    int shikimoriId, {
    bool refresh = false,
    String? nameHint,
  }) async {
    final cacheKey = CacheKeys.sourcesByShikimori(shikimoriId);
    if (!refresh && _cache.hasFresh(cacheKey)) {
      final cached = _cache.get<List<UnifiedSource>>(cacheKey);
      if (cached != null) return cached;
    }

    return _cache.getOrLoad(
      cacheKey,
      () => _loadAllSources(shikimoriId, nameHint: nameHint),
      ttl: _sourcesTtl,
      forceRefresh: refresh,
    );
  }

  Future<List<UnifiedSource>> _loadAllSources(
    int shikimoriId, {
    String? nameHint,
  }) async {
    UnifiedMetadata? base;
    try {
      base = await getBaseDetails(shikimoriId, titleHint: nameHint);
    } catch (_) {
      // Sources may still be found by ID or by the route's title hint.
    }

    return _sourceLoader.load(
      shikimoriId: shikimoriId,
      providers: _registry.enabledSources,
      metadata: base,
      nameHint: nameHint,
    );
  }

  /// Get full source details by provider and source ID.
  Future<UnifiedSource?> getSourceDetails(
    String providerId,
    String sourceId, {
    bool refresh = false,
  }) async {
    final provider = _registry.getSourceProvider(providerId);
    if (provider == null) return null;
    final cacheKey = CacheKeys.sourceDetails(providerId, sourceId);
    if (!refresh) {
      final cached = _cache.get<UnifiedSource>(cacheKey);
      if (cached != null) return cached;
    }
    UnifiedSource? result;
    try {
      result = await _requests.run<UnifiedSource?>(
        () => provider.getSource(sourceId),
        attempts: 2,
        timeout: const Duration(seconds: 8),
      );
    } catch (_) {
      return null;
    }
    if (result != null) {
      _cache.set(cacheKey, result, ttl: _sourcesTtl);
    }
    return result;
  }

  // ============ unified anime with sources ============

  /// Get anime with all sources (Shikimori metadata + video sources).
  ///
  /// Paints a partial result as soon as base metadata is ready, then fills in
  /// enrichment, sources and related anime in parallel.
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

    onPartial?.call(
      AnimeWithSources(
        shikimoriAnime: _mapper.toDetails(baseDetails),
        sources: const [],
        related: const [],
      ),
    );

    // 2. Parallel load: enriched metadata + sources + related.
    final results = await Future.wait([
      getEnrichedMetadata(shikimoriId, refresh: refresh, base: baseDetails),
      findSourcesByShikimoriId(
        shikimoriId,
        refresh: refresh,
        nameHint: baseDetails.title,
      ),
      _loadRelated(baseDetails),
    ]);
    final enriched = results[0] as UnifiedMetadata;
    final sources = results[1] as List<UnifiedSource>;
    final related = results[2] as List<ShikimoriAnime>;

    // 3. Convert enriched metadata to legacy ShikimoriAnimeDetails for UI.
    final shikimoriDetails = _mapper.toDetails(enriched);

    // 4. Build AnimeSource objects from UnifiedSources.
    final animeSources = _mapper.toSources(shikimoriDetails, sources);

    // 5. Deduplicate by voiceover.
    final deduplicated = _deduplicateSources(animeSources);

    final result = AnimeWithSources(
      shikimoriAnime: shikimoriDetails,
      sources: deduplicated,
      related: related,
    );

    _cache.set(cacheKey, result, ttl: _animeWithSourcesTtl);
    return result;
  }

  Future<List<ShikimoriAnime>> _loadRelated(UnifiedMetadata base) async {
    final franchise = base.franchise;
    if (franchise == null || franchise.isEmpty) return const [];
    try {
      final items = await _requests.run(
        () => getRelatedByFranchise(franchise, limit: 30),
        timeout: const Duration(seconds: 5),
      );
      final filtered = items
          .where((anime) => anime.shikimoriId != base.shikimoriId)
          .toList();
      filtered.sort((a, b) {
        final aYear = a.year ?? 9999;
        final bYear = b.year ?? 9999;
        return aYear.compareTo(bYear);
      });
      return filtered.map(_mapper.toAnime).toList();
    } catch (_) {
      return const [];
    }
  }

  List<AnimeSource> _deduplicateSources(List<AnimeSource> sources) {
    final seen = <String>{};
    final result = <AnimeSource>[];

    for (final source in sources) {
      // Include sourceType in key so voiceovers with same name from different
      // providers are both shown (e.g., "анидуб" from anilibria vs animevost).
      final key =
          '${source.sourceType}:${normalizeTitle(source.voiceover.title)}:'
          '${source.voiceover.translation.identity}';
      if (seen.add(key.isEmpty ? source.id : key)) {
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
    );
    _cache.invalidateWhere((key) => key.startsWith(prefix));
  }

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

  /// Resolve an episode stream URL via the injected resolver.
  Future<String?> resolveStream(
    AnimeEpisode episode, {
    String quality = 'auto',
  }) async {
    final stream = await resolveStreamDetailed(episode, quality: quality);
    return stream?.url;
  }

  /// Resolve an episode to a direct stream including playback headers.
  ///
  /// The heavy lifting (embed resolvers, provider-specific lazy resolution and
  /// caching) lives in [AppServices]; this method only handles direct episode
  /// URLs and forwards everything else to the injected resolver.
  @override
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

    final detailed = _streamResolverDetailed;
    if (detailed != null) {
      try {
        final stream = await detailed(
          episode,
          quality: quality,
        ).timeout(const Duration(seconds: 30));
        return stream != null && stream.isPlayable && !stream.isExpired
            ? stream
            : null;
      } catch (_) {
        return null;
      }
    }

    final resolver = _streamResolver;
    if (resolver != null) {
      try {
        final url = await resolver(
          episode,
          quality: quality,
        ).timeout(const Duration(seconds: 30));
        if (url != null && url.isNotEmpty) {
          final stream = ResolvedStream(
            url: url,
            headers: episode.streamHeaders,
            kind: StreamKind.fromUrl(url),
          );
          return stream.isPlayable && !stream.isExpired ? stream : null;
        }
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

  /// Franchise releases for a release id (best-effort; sources do not expose
  /// a franchise endpoint, so this returns related anime by Shikimori when
  /// available, otherwise an empty list).
  Future<List<AnimeFranchise>> franchises(
    int releaseId, {
    bool refresh = false,
  }) async {
    // Source providers do not expose a franchise endpoint. Return empty so the
    // legacy flow degrades gracefully instead of failing.
    return const [];
  }
}
