// Shikimori client — primary metadata provider.
import 'dart:async';

import 'package:anishka/config/shikimori_config.dart';
import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/metadata/metadata_provider.dart';
import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/models/anime_relation.dart';
import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:dio/dio.dart';

class Shikimori
    implements
        CatalogMetadataProvider,
        FilteredSearchMetadataProvider,
        RelatedMetadataProvider {
  Shikimori({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: ShikimoriConfig.apiBase,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 8),
              headers: {
                'User-Agent': 'anishka/1.0',
                'Accept': 'application/json',
              },
            ),
          );

  final Dio _dio;

  @override
  String get displayName => 'shikimori';

  @override
  String get id => 'shikimori';

  @override
  Future<List<UnifiedMetadata>> search({
    required String query,
    int limit = 50,
  }) => searchFiltered(query: query, limit: limit);

  @override
  Future<List<UnifiedMetadata>> searchFiltered({
    required String query,
    int limit = 50,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  }) async {
    try {
      final response = await _dio.get(
        '/animes',
        queryParameters: {
          if (query.trim().isNotEmpty) 'search': query.trim(),
          'limit': limit.clamp(1, 50),
          ...filters.toQueryParameters(),
        },
      );
      return _animeList(response.data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<AnimeGenre>> getGenres() async {
    try {
      final response = await _dio.get('/genres');
      if (response.data is! List) {
        throw const FormatException('Ответ Shikimori должен быть списком.');
      }
      final genres = <int, AnimeGenre>{};
      for (final entry in response.data as List) {
        if (entry is! Map || entry['entry_type'] != 'Anime') continue;
        final id = asInt(entry['id']) ?? 0;
        final russian = asString(entry['russian'])?.trim() ?? '';
        final name = russian.isEmpty
            ? asString(entry['name'])?.trim() ?? ''
            : russian;
        if (id > 0 && name.isNotEmpty) {
          genres[id] = AnimeGenre(id: id, name: name.toLowerCase());
        }
      }
      return List.unmodifiable(
        genres.values.toList()..sort((a, b) => a.name.compareTo(b.name)),
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<UnifiedMetadata?> getDetails(int shikimoriId) async {
    try {
      final response = await _dio.get('/animes/$shikimoriId');
      if (response.data is! Map) {
        throw const FormatException('Ответ Shikimori имеет неверный формат.');
      }
      final details = ShikimoriAnimeDetails.fromJson(asMap(response.data));
      if (details.id <= 0 || details.id != shikimoriId) {
        throw const FormatException(
          'Ответ Shikimori содержит неверный ID аниме.',
        );
      }
      return _toUnifiedFromDetails(details);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<String>> getScreenshots(int shikimoriId) async {
    try {
      final response = await _dio.get('/animes/$shikimoriId/screenshots');
      final data = response.data;
      if (data is! List) {
        throw const FormatException('Ответ Shikimori имеет неверный формат.');
      }
      return data
          .whereType<Map>()
          .map((item) => item['original'])
          .whereType<String>()
          .map(ShikimoriConfig.imageUrl)
          .whereType<String>()
          .toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<UnifiedMetadata>> getRelatedByFranchise(
    String franchise, {
    int limit = 30,
  }) async {
    try {
      final response = await _dio.get(
        '/animes',
        queryParameters: {
          'franchise': franchise,
          'limit': limit,
          'order': 'popularity',
        },
      );
      return _animeList(response.data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<List<RelatedAnimeMetadata>> getRelatedByAnimeId(
    int shikimoriId, {
    int limit = 30,
  }) async {
    if (shikimoriId <= 0 || limit <= 0) return const [];
    try {
      final response = await _dio.get('/animes/$shikimoriId/related');
      if (response.data is! List) {
        throw const FormatException('Ответ Shikimori должен быть списком.');
      }

      final results = <RelatedAnimeMetadata>[];
      final seenIds = <int>{};
      for (final item in response.data as List) {
        if (item is! Map) continue;
        final relation = AnimeRelationType.fromApi(asString(item['relation']));
        final animeMap = asMap(item['anime']);
        if (relation == null || animeMap.isEmpty) continue;

        // The endpoint also returns manga relations. Only anime entries can
        // be opened by the app's canonical anime route.
        final anime = ShikimoriAnime.fromJson(animeMap);
        if (anime.id <= 0 ||
            anime.id == shikimoriId ||
            !seenIds.add(anime.id)) {
          continue;
        }

        results.add(
          RelatedAnimeMetadata(
            anime: _toUnifiedFromCompact(anime),
            relationType: relation,
          ),
        );
        if (results.length >= limit) break;
      }
      return List.unmodifiable(results);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Get popular/ongoing anime for home page.
  ///
  /// Shikimori paginates with `page`; each page holds up to 50 items.
  @override
  Future<List<UnifiedMetadata>> getPopular({
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  }) async {
    try {
      final queryParams = <String, dynamic>{
        'limit': limit,
        'page': page < 1 ? 1 : page,
        'order': order,
      };
      if (status != null) queryParams['status'] = status;
      if (kind != null) queryParams['kind'] = kind;
      if (query.trim().isNotEmpty) queryParams['search'] = query.trim();

      final response = await _dio.get('/animes', queryParameters: queryParams);
      return _animeList(response.data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  UnifiedMetadata _toUnifiedFromCompact(ShikimoriAnime anime) =>
      UnifiedMetadata(
        id: anime.id,
        shikimoriId: anime.id,
        title: anime.displayTitle,
        englishTitle: null,
        japaneseTitle: null,
        synopsis: null,
        description: null,
        score: asDouble(anime.score),
        year: anime.year,
        episodes: anime.episodes,
        duration: null,
        status: anime.status,
        kind: anime.kind,
        genres: const [],
        studios: const [],
        posterUrl: anime.posterOriginalUrl ?? anime.posterUrl,
        backgroundUrl: anime.backgroundUrl,
        trailerUrl: null,
        trailerThumbnail: null,
        trailerSite: null,
        screenshots: const [],
        ageRating: null,
        franchise: null,
      );

  List<UnifiedMetadata> _animeList(Object? data) {
    if (data is! List) {
      throw const FormatException('Ответ Shikimori должен быть списком.');
    }
    final results = <UnifiedMetadata>[];
    for (final item in data) {
      if (item is! Map) continue;
      final anime = ShikimoriAnime.fromJson(asMap(item));
      if (anime.id <= 0) continue;
      results.add(_toUnifiedFromCompact(anime));
    }
    return results;
  }

  UnifiedMetadata _toUnifiedFromDetails(ShikimoriAnimeDetails anime) =>
      UnifiedMetadata(
        id: anime.id,
        shikimoriId: anime.id,
        title: anime.russian.isNotEmpty ? anime.russian : anime.name,
        romajiTitle: anime.name,
        englishTitle: anime.english?.isNotEmpty == true
            ? anime.english!.first
            : null,
        japaneseTitle: anime.japanese?.isNotEmpty == true
            ? anime.japanese!.first
            : null,
        synopsis: null,
        description: anime.descriptionText,
        score: anime.scoreValue,
        year: anime.year,
        episodes: anime.episodes,
        duration: anime.duration,
        status: anime.status,
        kind: anime.kind,
        genres: anime.allGenres,
        studios: anime.allStudios,
        posterUrl: anime.posterOriginalUrl ?? anime.posterUrl,
        backgroundUrl: anime.backgroundUrl ?? anime.metadataBackground,
        trailerUrl: anime.trailerUrl,
        trailerThumbnail: anime.trailerThumbnail,
        trailerSite: anime.trailerSite,
        screenshots: anime.screenshots,
        ageRating: anime.rating,
        franchise: anime.franchise,
      );
}
