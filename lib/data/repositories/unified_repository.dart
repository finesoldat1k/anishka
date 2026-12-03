// Unified repository - the single data layer for the whole app.
//
// Orchestrates metadata providers (catalog/search/details/enrichment) and
// source providers (video playback) behind one interface. Every call is
// fault-tolerant: a dead or slow source never blocks the page, results are
// cached in memory + disk (offline-first), and transient failures are
// retried with short, bounded timeouts.

import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/anilist_posters.dart';
import 'package:anishka/data/api/metadata/shikimori.dart';
import 'package:anishka/data/api/service_registry.dart';
import 'package:anishka/data/api/sources/yani.dart' as yani_src;
import 'package:anishka/data/cache/unified_cache.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_franchise.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/repositories/anime_repository.dart';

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
    this._posterFallback,
  });

  final ApiServiceRegistry _registry;
  final UnifiedCache _cache;

  /// Optional AniList lookup for Shikimori entries whose poster is missing.
  final AniListPosterService? _posterFallback;

  /// Resolve an episode stream URL (injected by [AppServices]).
  final Future<String?> Function(AnimeEpisode, {required String quality})?
  _streamResolver;

  /// Resolve an episode stream with playback headers (injected by [AppServices]).
  final Future<ResolvedStream?> Function(
    AnimeEpisode, {
    required String quality,
  })?
  _streamResolverDetailed;

  // ============ retry / timeout helpers ============

  /// Run [action] with up to [attempts] attempts and a per-attempt timeout.
  /// The last error is thrown if every attempt fails.
  Future<T> _withRetry<T>(
    Future<T> Function() action, {
    int attempts = 2,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    Exception? last;
    for (var i = 0; i < attempts; i++) {
      try {
        return await action().timeout(timeout);
      } catch (e) {
        // Retrying an authorization/not-found/rate-limit response immediately
        // cannot fix it and amplifies pressure on the provider.
        if (e is ApiException &&
            e.statusCode != null &&
            e.statusCode! >= 400 &&
            e.statusCode! < 500 &&
            e.statusCode != 408) {
          rethrow;
        }
        if (e is FormatException) rethrow;
        last = e is Exception ? e : Exception(e.toString());
      }
    }
    throw last!;
  }

  /// Run [action] best-effort: never throws, returns [onError] (default null)
  /// on any failure. Used for optional enrichment that must not block the page.
  Future<T?> _safe<T>(Future<T?> Function() action, {T? onError}) async {
    try {
      return await action();
    } catch (_) {
      return onError;
    }
  }

  /// Fill missing card posters from AniList (best-effort).
  ///
  /// Shikimori publishes `missing_original.jpg` for many newly added ongoing
  /// entries. The model hides that placeholder, so those cards used to render
  /// only the film icon. AniList uses the same MAL IDs and usually has the
  /// real artwork already.
  Future<List<ShikimoriAnime>> _withCardPosters(
    List<ShikimoriAnime> items,
  ) async {
    final fallback = _posterFallback;
    if (fallback == null || items.isEmpty) return items;
    final missing = items
        .where((item) => item.posterUrl == null)
        .map((item) => item.id)
        .toList();
    if (missing.isEmpty) return items;

    final posters = await fallback
        .postersForIds(missing)
        .timeout(
          const Duration(seconds: 4),
          onTimeout: () => const <int, String>{},
        );
    if (posters.isEmpty) return items;
    return [
      for (final item in items)
        if (item.posterUrl == null && posters[item.id] != null)
          item.copyWith(
            image: ShikimoriImage(
              original: posters[item.id],
              preview: posters[item.id],
              x96: posters[item.id],
              x48: posters[item.id],
            ),
          )
        else
          item,
    ];
  }

  Future<UnifiedMetadata> _withPosterFallback(UnifiedMetadata value) async {
    final fallback = _posterFallback;
    if (fallback == null || value.posterUrl != null || value.shikimoriId <= 0) {
      return value;
    }
    final poster = await fallback
        .posterFor(value.shikimoriId)
        .timeout(const Duration(seconds: 4), onTimeout: () => null);
    if (poster == null || poster.isEmpty) return value;
    return value.copyWith(posterUrl: poster);
  }

  /// Batched poster fallback for search results.
  Future<List<UnifiedMetadata>> _withMetadataPosters(
    List<UnifiedMetadata> items,
  ) async {
    final fallback = _posterFallback;
    if (fallback == null || items.isEmpty) return items;
    final missing = items
        .where((item) => item.posterUrl == null && item.shikimoriId > 0)
        .map((item) => item.shikimoriId)
        .toList();
    if (missing.isEmpty) return items;

    final posters = await fallback
        .postersForIds(missing)
        .timeout(
          const Duration(seconds: 4),
          onTimeout: () => const <int, String>{},
        );
    if (posters.isEmpty) return items;
    return [
      for (final item in items)
        if (item.posterUrl == null && posters[item.shikimoriId] != null)
          item.copyWith(posterUrl: posters[item.shikimoriId])
        else
          item,
    ];
  }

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
        final list = await _loadPopularFromProvider(
          provider,
          limit,
          order,
          status,
          kind,
          page: page,
        );
        receivedResponse = true;
        if (list.isNotEmpty) {
          _registry.reportMetadataSuccess(provider.id);
          final enriched = await _withCardPosters(list.take(limit).toList());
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

  /// Load popular items from a single provider with retry.
  Future<List<ShikimoriAnime>> _loadPopularFromProvider(
    MetadataProvider provider,
    int limit,
    String order,
    String? status,
    String? kind, {
    int page = 1,
  }) async {
    if (provider is Shikimori) {
      final list = await _withRetry(
        () => provider.getPopular(
          limit: limit,
          page: page,
          order: order,
          status: status,
          kind: kind,
        ),
        attempts: 2,
        timeout: const Duration(seconds: 8),
      );
      return list
          .map(_convertToShikimoriAnime)
          .where((anime) => anime.id > 0)
          .toList();
    } else {
      // Other providers: search for popular anime
      final list = await _safe<List<UnifiedMetadata>>(
        () => provider
            .search(query: 'popular', limit: limit)
            .timeout(const Duration(seconds: 8)),
        onError: null,
      );
      if (list == null) {
        throw const ApiException('не удалось загрузить каталог.');
      }
      return list.map(_convertToShikimoriAnime).toList();
    }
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
        final list = await _withRetry<List<UnifiedMetadata>>(
          () => provider.search(query: trimmed, limit: limit),
          attempts: 2,
          timeout: const Duration(seconds: 8),
        );
        receivedResponse = true;
        if (list.isNotEmpty) {
          _registry.reportMetadataSuccess(provider.id);
          final enriched = await _withMetadataPosters(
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
    return results.map(_convertToShikimoriAnime).toList();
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
    return _convertToShikimoriDetails(base);
  }

  /// Enriched details — all providers contribute all fields.
  Future<ShikimoriAnimeDetails> getAnimeDetails(
    int id, {
    bool refresh = false,
  }) async {
    final enriched = await getEnrichedMetadata(id, refresh: refresh);
    return _convertToShikimoriDetails(enriched);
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
    final shikimori = _registry.getMetadataProvider('shikimori') as Shikimori?;
    if (shikimori != null) {
      try {
        final cacheKey = CacheKeys.shikimoriDetails(shikimoriId);
        final result = await _cache.getOrLoadPersistent<UnifiedMetadata>(
          key: cacheKey,
          loader: () async {
            final details = await _withRetry<UnifiedMetadata?>(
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
          return await _withPosterFallback(result);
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
            final results = await Future.wait(
              otherProviders.map((p) async {
                try {
                  final list = await p
                      .search(query: titleHint, limit: 5)
                      .timeout(const Duration(seconds: 8));
                  return list.where((m) => m.title.isNotEmpty).toList();
                } catch (_) {
                  return <UnifiedMetadata>[];
                }
              }),
            );
            for (final list in results) {
              if (list.isNotEmpty) return list.first;
            }
            throw Exception('Аниме не найдено: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) return result;
      } catch (_) {
        // Fall through to the provider-specific lookup below.
      }
    }

    // 3. Try Yani by shikimoriId directly (Yani indexes by shikimori_id).
    final yani = _registry.getMetadataProvider('yani');
    if (yani != null) {
      try {
        final cacheKey = CacheKeys.yaniDetails(shikimoriId);
        final result = await _cache.getOrLoadPersistent<UnifiedMetadata>(
          key: cacheKey,
          loader: () async {
            final byId = await yani
                .getDetails(shikimoriId)
                .timeout(const Duration(seconds: 8));
            if (byId != null && byId.title.isNotEmpty) return byId;
            throw Exception('Аниме не найдено в Yani: $shikimoriId');
          },
          ttl: _detailsTtl,
          forceRefresh: refresh,
          decoder: (json) =>
              UnifiedMetadata.fromJson(json as Map<String, dynamic>),
          encoder: (value) => value.toJson(),
        );
        if (result.title.isNotEmpty) return result;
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
        final list = await _withRetry<List<String>>(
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
    final shikimori = _registry.getMetadataProvider('shikimori');
    if (shikimori == null) return const [];

    try {
      final items = await _withRetry<List<UnifiedMetadata>>(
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
    final futures = <Future<UnifiedMetadata?>>[];
    for (final provider in providers) {
      futures.add(_safe(() => provider.getDetails(shikimoriId)).then((m) => m));
    }

    final results = await Future.wait(futures);

    // Also get screenshots from all providers.
    final screenshotsFuture = getScreenshots(shikimoriId);
    final screenshots = await screenshotsFuture;

    return _mergeMetadata(
      base,
      results.whereType<UnifiedMetadata>().toList(),
      screenshots,
    ).copyWith(shikimoriId: shikimoriId);
  }

  /// Merge metadata from multiple providers into one unified record.
  ///
  /// Identity (shikimoriId, title) comes from [base]. Every other field is
  /// filled from the first enrichment provider that has a non-null value.
  /// This way if Shikimori lacks a poster but Jikan has it, Jikan's poster
  /// is used. If Shikimori is down entirely, Yani's data fills the gaps.
  UnifiedMetadata _mergeMetadata(
    UnifiedMetadata base,
    List<UnifiedMetadata> enrichments,
    List<String> screenshots,
  ) {
    String? posterUrl = base.posterUrl;
    String? backgroundUrl = base.backgroundUrl;
    double? score = base.score;
    int? year = base.year;
    int? episodes = base.episodes;
    int? duration = base.duration;
    String? description = base.description;
    String? englishTitle = base.englishTitle;
    String? japaneseTitle = base.japaneseTitle;
    String? status = base.status;
    String? kind = base.kind;
    String? ageRating = base.ageRating;
    List<String> genres = base.genres;
    List<String> studios = base.studios;
    List<String> allScreenshots = [...base.screenshots, ...screenshots];

    for (final m in enrichments) {
      posterUrl ??= m.posterUrl;
      backgroundUrl ??= m.backgroundUrl;
      score ??= m.score;
      year ??= m.year;
      episodes ??= m.episodes;
      duration ??= m.duration;
      description ??= m.description;
      englishTitle ??= m.englishTitle;
      japaneseTitle ??= m.japaneseTitle;
      status ??= m.status;
      kind ??= m.kind;
      ageRating ??= m.ageRating;
      if (genres.isEmpty && m.genres.isNotEmpty) genres = m.genres;
      if (studios.isEmpty && m.studios.isNotEmpty) studios = m.studios;
      allScreenshots.addAll(m.screenshots);
    }

    final uniqueScreenshots = allScreenshots.toSet().toList();

    return base.copyWith(
      posterUrl: posterUrl,
      backgroundUrl: backgroundUrl,
      score: score,
      year: year,
      episodes: episodes,
      duration: duration,
      description: description,
      englishTitle: englishTitle,
      japaneseTitle: japaneseTitle,
      status: status,
      kind: kind,
      ageRating: ageRating,
      genres: genres,
      studios: studios,
      screenshots: uniqueScreenshots,
    );
  }

  List<String> _buildSearchQueries(UnifiedMetadata base) {
    final queries = <String>[];
    void add(String? value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return;
      if (queries.any((q) => q.toLowerCase() == text.toLowerCase())) return;
      queries.add(text);
    }

    add(base.title);
    add(base.englishTitle);
    add(base.japaneseTitle);
    return queries.take(3).toList();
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
    final base = await _safe<UnifiedMetadata>(
      () => getBaseDetails(shikimoriId, titleHint: nameHint),
    );

    final queries = <String>[];
    void addQuery(String? value) {
      final text = value?.trim() ?? '';
      if (text.isEmpty) return;
      if (queries.any((item) => item.toLowerCase() == text.toLowerCase())) {
        return;
      }
      queries.add(text);
    }

    if (base != null) {
      for (final query in _buildSearchQueries(base)) {
        addQuery(query);
      }
    }
    addQuery(nameHint);

    final providers = _registry.enabledSources;
    final priority = <String, int>{
      for (final (index, provider) in providers.indexed) provider.id: index,
    };
    final futures = <Future<List<UnifiedSource>>>[];
    for (final provider in providers) {
      futures.add(
        _safe<List<UnifiedSource>>(
          () => _loadFromProvider(provider, shikimoriId, base, queries),
          onError: const <UnifiedSource>[],
        ).then((result) => result ?? const <UnifiedSource>[]),
      );
    }

    final results = await Future.wait(futures);
    final allSources = <UnifiedSource>[];
    for (final sources in results) {
      allSources.addAll(sources);
    }

    // Respect the user-defined provider order from the registry instead of a
    // hard-coded list.
    allSources.sort(
      (a, b) => (priority[a.providerId] ?? priority.length).compareTo(
        priority[b.providerId] ?? priority.length,
      ),
    );
    return allSources;
  }

  Future<List<UnifiedSource>> _loadFromProvider(
    SourceProvider provider,
    int shikimoriId,
    UnifiedMetadata? base,
    List<String> queries,
  ) async {
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    // Yani keeps a dedicated lookup: its API indexes Shikimori ids and groups
    // videos by studio, which the generic provider contract cannot express.
    if (provider is yani_src.Yani) {
      final fetched = await provider
          .findSources(shikimoriId, queries: queries)
          .timeout(const Duration(seconds: 20));
      return fetched ?? const [];
    }

    final hint = base?.title ?? (queries.isEmpty ? null : queries.first);

    // 1. Preferred path: provider knows how to map a Shikimori id.
    try {
      final found = await _withinDeadline(
        () => provider.findByShikimoriId(shikimoriId, nameHint: hint),
        deadline,
      );
      final usable = await _expandSources(provider, found, deadline);
      if (usable.isNotEmpty) return usable;
    } catch (_) {
      // Fall back to title search.
    }

    // 2. Title search fallback for providers without Shikimori mapping.
    for (final query in queries.take(3)) {
      if (!deadline.isAfter(DateTime.now())) break;
      try {
        final results = await _withinDeadline(
          () => provider.search(query),
          deadline,
        );
        final best = _bestTitleMatch(results, query, base);
        if (best == null) continue;
        final expanded = await _expandSource(provider, best, deadline);
        if (expanded != null && expanded.episodes.isNotEmpty) {
          return [expanded];
        }
      } catch (_) {
        // Try the next title variant.
      }
    }
    return const [];
  }

  Future<List<UnifiedSource>> _expandSources(
    SourceProvider provider,
    List<UnifiedSource> sources,
    DateTime deadline,
  ) async {
    final result = <UnifiedSource>[];
    for (final source in sources) {
      final expanded = await _expandSource(provider, source, deadline);
      if (expanded != null && expanded.episodes.isNotEmpty) {
        result.add(expanded);
      }
    }
    return result;
  }

  Future<UnifiedSource?> _expandSource(
    SourceProvider provider,
    UnifiedSource source,
    DateTime deadline,
  ) async {
    if (source.episodes.isNotEmpty) return source;
    try {
      final full = await _withinDeadline(
        () => provider.getSource(source.id),
        deadline,
      );
      if (full != null) return full;
    } catch (_) {
      // Keep the lightweight search result.
    }
    return source;
  }

  Future<T> _withinDeadline<T>(Future<T> Function() action, DateTime deadline) {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      throw TimeoutException('source lookup timed out');
    }
    return action().timeout(remaining);
  }

  UnifiedSource? _bestTitleMatch(
    List<UnifiedSource> sources,
    String query,
    UnifiedMetadata? base,
  ) {
    if (sources.isEmpty) return null;
    final targets = <String>[
      if (base != null) ...[
        base.title,
        if (base.englishTitle != null) base.englishTitle!,
        if (base.japaneseTitle != null) base.japaneseTitle!,
      ],
      query,
    ].map(_normalizeTitle).where((item) => item.isNotEmpty).toSet().toList();

    UnifiedSource? best;
    var bestScore = 0;
    for (final source in sources) {
      final title = _normalizeTitle(source.title);
      if (title.isEmpty) continue;
      for (final target in targets) {
        var score = 0;
        if (title == target) {
          score = 100;
        } else if (title.contains(target) || target.contains(title)) {
          score = 60;
        } else {
          final left = title.split(' ').toSet();
          final right = target.split(' ').toSet();
          score = left.intersection(right).length * 10;
        }
        if (score > bestScore) {
          bestScore = score;
          best = source;
        }
      }
    }
    if (bestScore <= 0) return null;
    return best;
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
      result = await _withRetry<UnifiedSource?>(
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
        shikimoriAnime: _convertToShikimoriDetails(baseDetails),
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
    final shikimoriDetails = _convertToShikimoriDetails(enriched);

    // 4. Build AnimeSource objects from UnifiedSources.
    final animeSources = _buildAnimeSources(shikimoriDetails, sources);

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
      final items = await _withRetry(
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
      return filtered.map(_convertToShikimoriAnime).toList();
    } catch (_) {
      return const [];
    }
  }

  List<AnimeSource> _buildAnimeSources(
    ShikimoriAnimeDetails shikimori,
    List<UnifiedSource> sources,
  ) {
    final animeSources = <AnimeSource>[];

    for (final source in sources) {
      if (source.episodes.isEmpty) continue;

      final episodes = source.episodes.map(_convertEpisode).toList()
        ..sort((a, b) => a.ordinal.compareTo(b.ordinal));

      final release = AnimeRelease(
        id: shikimori.id,
        alias: '',
        name: shikimori.displayTitle,
        englishName: shikimori.name,
        description: shikimori.descriptionText,
        year: shikimori.year,
        type: shikimori.kind,
        season: null,
        ageRating: shikimori.rating?.toUpperCase(),
        shikimoriRating: shikimori.scoreValue,
        internalRating: null,
        posterPath: shikimori.posterOriginalUrl ?? shikimori.metadataPoster,
        posterThumbPath: shikimori.posterUrl,
        backgroundPath: shikimori.backgroundUrl ?? shikimori.metadataBackground,
        isOngoing: shikimori.isOngoing,
        isInProduction: shikimori.status == 'anons',
        episodesTotal: episodes.length,
        genres: shikimori.allGenres,
        members: const [],
        episodes: episodes,
        publishDay: null,
        blockedByGeo: false,
        blockedByCopyrights: false,
        freshAt: null,
        notification: null,
        shikimoriId: shikimori.id,
      );

      final voiceover = GenericVoiceover(
        id:
            '${source.providerId}_${_stableId(source.title)}'
            '${source.translation.identity == const TranslationInfo().identity ? '' : '_${source.translation.identity}'}',
        title: source.title,
        subtitle: source.subtitle ?? '${source.providerId} · ${source.title}',
        source: source.providerId,
        // Older caches from these providers put anime frames in the logo field.
        logoUrl:
            const {'kodik', 'hdrezka', 'sameband'}.contains(source.providerId)
            ? null
            : source.logoUrl,
        episodeCount: episodes.length,
        translation: source.translation,
      );

      animeSources.add(
        AnimeSource(
          id: source.id,
          shikimoriAnime: shikimori,
          release: release,
          voiceover: voiceover,
          sourceType: source.providerId,
        ),
      );
    }

    return animeSources;
  }

  List<AnimeSource> _deduplicateSources(List<AnimeSource> sources) {
    final seen = <String>{};
    final result = <AnimeSource>[];

    for (final source in sources) {
      // Include sourceType in key so voiceovers with same name from different
      // providers are both shown (e.g., "анидуб" from anilibria vs animevost).
      final key =
          '${source.sourceType}:${_normalizeTitle(source.voiceover.title)}:'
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

  String _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.toLowerCase().codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  String _normalizeTitle(String? value) {
    if (value == null) return '';
    return value
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'[^a-zа-я0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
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
    final sources = _buildAnimeSources(source.shikimoriAnime, [fresh]);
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
            if (item.ordinal == episode.ordinal) return _convertEpisode(item);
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
    final source = await _withRetry(
      () => anilibria.getSource(id.toString()),
      attempts: 2,
      timeout: const Duration(seconds: 8),
    );
    if (source == null || source.episodes.isEmpty) {
      throw Exception('Release not found: $id');
    }
    return _animeReleaseFromSource(id, source);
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

  AnimeRelease _animeReleaseFromSource(int id, UnifiedSource source) {
    final episodes =
        source.episodes
            .map(
              (e) => AnimeEpisode(
                id: e.id,
                ordinal: e.ordinal,
                name: e.title,
                hls480: e.hls480,
                hls720: e.hls720,
                hls1080: e.hls1080,
                durationSeconds: e.duration,
                previewPath: e.posterUrl,
                openingStart: e.openingStart,
                openingStop: e.openingStop,
                endingStart: e.endingStart,
                endingStop: e.endingStop,
                sortOrder: e.ordinal,
                resolverSource: e.resolverSource,
                resolverId: e.resolverId,
                embedUrl: e.embedUrl,
                embedLabel: e.embedLabel,
                streamHeaders: e.streamHeaders,
              ),
            )
            .toList()
          ..sort((a, b) => a.ordinal.compareTo(b.ordinal));

    return AnimeRelease(
      id: id,
      alias: '',
      name: source.title,
      englishName: source.title,
      description: '',
      year: null,
      type: null,
      season: null,
      ageRating: null,
      shikimoriRating: null,
      internalRating: null,
      posterPath: source.logoUrl,
      posterThumbPath: source.logoUrl,
      backgroundPath: null,
      isOngoing: false,
      isInProduction: false,
      episodesTotal: episodes.length,
      genres: const [],
      members: const [],
      episodes: episodes,
      publishDay: null,
      blockedByGeo: false,
      blockedByCopyrights: false,
      freshAt: null,
      notification: null,
      shikimoriId: null,
    );
  }

  // ============ legacy model conversion ============

  ShikimoriAnimeDetails _convertToShikimoriDetails(UnifiedMetadata m) {
    return ShikimoriAnimeDetails(
      id: m.shikimoriId > 0 ? m.shikimoriId : m.id,
      name: m.englishTitle ?? m.title,
      russian: m.title,
      kind: m.kind ?? 'tv',
      score: (m.score ?? 0).toString(),
      status: m.status ?? 'released',
      episodes: m.episodes ?? 0,
      episodesAired: m.episodes ?? 0,
      image: ShikimoriImage(
        original: m.posterUrl,
        preview: m.posterUrl,
        x96: null,
        x48: null,
      ),
      url: '',
      airedOn: null,
      releasedOn: null,
      duration: m.duration,
      description: m.description ?? '',
      descriptionHtml: m.description,
      rating: m.ageRating,
      english: m.englishTitle != null ? [m.englishTitle!] : null,
      japanese: m.japaneseTitle != null ? [m.japaneseTitle!] : null,
      synonyms: null,
      genres: m.genres
          .map((g) => ShikimoriGenre(id: g.hashCode, name: g, russian: g))
          .toList(),
      studios: m.studios
          .map((s) => ShikimoriStudio(id: s.hashCode, name: s))
          .toList(),
      videos: const [],
      trailerUrl: m.trailerUrl,
      trailerThumbnail: m.trailerThumbnail,
      trailerSite: m.trailerSite,
      screenshots: m.screenshots,
      franchise: m.franchise,
      metadataPoster: m.posterUrl,
      metadataBackground: m.backgroundUrl,
      metadataScore: m.score,
      metadataYear: m.year,
      metadataEpisodes: m.episodes,
      metadataDuration: m.duration,
      metadataDescription: m.description,
      metadataEnglishTitle: m.englishTitle,
      metadataGenres: m.genres,
      metadataStudios: m.studios,
      anilibriaPosterFallback: null,
      anilibriaBackgroundFallback: null,
    );
  }

  ShikimoriAnime _convertToShikimoriAnime(UnifiedMetadata m) {
    return ShikimoriAnime(
      id: m.shikimoriId > 0 ? m.shikimoriId : m.id,
      name: m.englishTitle ?? m.title,
      russian: m.title,
      kind: m.kind ?? 'tv',
      score: (m.score ?? 0).toString(),
      status: m.status ?? 'released',
      episodes: m.episodes ?? 0,
      episodesAired: m.episodes ?? 0,
      image: ShikimoriImage(
        original: m.posterUrl,
        preview: m.posterUrl,
        x96: null,
        x48: null,
      ),
      url: '',
      airedOn: m.year != null ? '${m.year}-01-01' : null,
      releasedOn: null,
    );
  }

  AnimeEpisode _convertEpisode(UnifiedEpisode e) {
    return AnimeEpisode(
      id: e.id,
      ordinal: e.ordinal,
      name: e.title,
      hls480: e.hls480,
      hls720: e.hls720,
      hls1080: e.hls1080,
      durationSeconds: e.duration,
      previewPath: e.posterUrl,
      openingStart: e.openingStart,
      openingStop: e.openingStop,
      endingStart: e.endingStart,
      endingStop: e.endingStop,
      sortOrder: e.ordinal,
      resolverSource: e.resolverSource,
      resolverId: e.resolverId,
      embedUrl: e.embedUrl,
      embedLabel: e.embedLabel,
      streamHeaders: e.streamHeaders,
      subtitles: e.subtitles,
    );
  }
}
