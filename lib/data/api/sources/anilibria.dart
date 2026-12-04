import 'dart:convert';

import 'package:anishka/config/api_config.dart';
import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/sources/source_provider.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/utils/json_utils.dart';
import 'package:dio/dio.dart';

class AniLibria implements SourceProvider {
  AniLibria({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: ApiConfig.apiBase,
              connectTimeout: const Duration(seconds: 18),
              receiveTimeout: const Duration(seconds: 24),
              sendTimeout: const Duration(seconds: 12),
              headers: const {
                'Accept': 'application/json',
                'Accept-Language': 'ru',
              },
            ),
          );

  final Dio _dio;

  @override
  String get displayName => 'anilibria';

  @override
  String get id => 'anilibria';

  /// Decodes JSON responses and converts transport or format failures to API errors.
  Future<Object?> _get(String path, {Map<String, dynamic>? query}) async {
    try {
      final response = await _dio.get<Object?>(path, queryParameters: query);
      final data = response.data;
      if (data is String) {
        final text = data.trimLeft();
        if (text.startsWith('{') || text.startsWith('[')) {
          return jsonDecode(text);
        }
        throw const ApiException('сервер вернул неожиданный ответ.');
      }
      return data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    } on FormatException {
      throw const ApiException('не удалось разобрать ответ сервера.');
    }
  }

  /// Searches releases by title; blank queries do not send a request.
  @override
  Future<List<UnifiedSource>> search(String query) async {
    final value = query.trim();
    if (value.isEmpty) return const [];
    final data = await _get('/app/search/releases', query: {'query': value});
    return asMapList(data)
        .map(AnimeRelease.fromJson)
        .where((release) => release.id > 0)
        .map(_toUnified)
        .toList();
  }

  /// Searches by [nameHint] and keeps releases matching the canonical catalog ID.
  /// AniLibria has no lookup by that ID, so a blank hint returns no results.
  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async {
    final hint = nameHint?.trim();
    if (hint == null || hint.isEmpty) return const [];
    final data = await _get(
      '/anime/catalog/releases',
      query: {'f[search]': hint, 'limit': 50},
    );
    return asMapList(asMap(data)['data'])
        .map(AnimeRelease.fromJson)
        .where(
          (release) => release.id > 0 && release.shikimoriId == shikimoriId,
        )
        .map(_toUnified)
        .toList();
  }

  /// Loads a release by a namespaced or numeric ID; invalid IDs and 404 return null.
  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    // Source ids are namespaced (`anilibria:8789`), but older callers may
    // still pass the bare numeric release id.
    final match = RegExp(r'(\d+)\s*$').firstMatch(sourceId.trim());
    final id = match == null ? null : int.tryParse(match.group(1)!);
    if (id == null) return null;
    try {
      final data = await _get('/anime/releases/$id');
      final map = asMap(data);
      if (map.isEmpty) return null;
      return _toUnified(AnimeRelease.fromJson(map));
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Maps native releases and skip intervals to the shared source contract.
  UnifiedSource _toUnified(AnimeRelease release) {
    final episodes = release.episodes
        .map(
          (e) => UnifiedEpisode(
            id: 'anilibria:${release.id}:${e.id}',
            ordinal: e.ordinal,
            title: e.name ?? 'серия ${e.ordinal}',
            duration: e.duration?.inSeconds,
            posterUrl: e.previewUrl,
            hls480: e.hls480,
            hls720: e.hls720,
            hls1080: e.hls1080,
            openingStart: e.openingStart,
            openingStop: e.openingStop,
            endingStart: e.endingStart,
            endingStop: e.endingStop,
          ),
        )
        .toList();

    final actors = release.voiceActors;
    final members = actors.isNotEmpty ? actors : release.members;

    return UnifiedSource(
      id: 'anilibria:${release.id}',
      providerId: 'anilibria',
      title: 'AniLibria',
      subtitle: members.isNotEmpty
          ? 'озвучка студии · ${members.map((m) => m.nickname).join(', ')}'
          : 'озвучка студии',
      logoUrl: 'https://anilibria.top/favicon.ico',
      episodeCount: episodes.length,
      episodes: episodes,
      hasDirectStreams: episodes.any((e) => e.hasDirectStream),
      requiresResolution: false,
    );
  }
}
