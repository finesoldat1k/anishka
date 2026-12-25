import 'dart:async';

import 'package:anishka/data/api/exceptions.dart';
import 'package:anishka/data/api/sources/source_provider.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_http.dart';
import 'package:anishka/data/services/source_modules/source_module_store.dart';
import 'package:anishka/utils/json_utils.dart';

typedef SourceModuleTrustPrompt = Future<bool> Function(SourceModule module);

/// Adapts a trusted external module to the regular source-provider contract.
class JsSourceModuleProvider
    implements
        SourceProvider,
        MultiTitleSourceProvider,
        StreamResolvableSourceProvider {
  JsSourceModuleProvider({required this.module, required this.manager});

  final SourceModule module;
  final JsSourceModuleManager manager;

  @override
  String get id => module.id;

  @override
  String get displayName => module.displayName;

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async {
    final result = await _execute('findByShikimoriId', {
      'shikimoriId': shikimoriId,
      if (nameHint != null && nameHint.trim().isNotEmpty)
        'nameHint': nameHint.trim(),
    });
    return _parseSources(result);
  }

  @override
  Future<List<UnifiedSource>?> findSources(
    int shikimoriId, {
    required List<String> queries,
  }) async {
    // The loader isolates providers. Propagate a failed lookup there instead
    // of turning a transport/worker failure into a negative cache entry.
    final result = await manager.execute(module, 'findSources', {
      'shikimoriId': shikimoriId,
      'queries': queries.take(8).toList(growable: false),
    });
    if (result == null) return null;
    final rows = result is Map ? result['sources'] : result;
    final parsed = _parseSources(result);
    if (rows is! List || rows.isNotEmpty && parsed.isEmpty) {
      throw const FormatException('некорректный список источников.');
    }
    return parsed;
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    final result = await _execute('getSource', {'sourceId': sourceId});
    try {
      return _parseSource(asMap(result));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<List<UnifiedSource>> search(String query) async {
    final result = await _execute('search', {'query': query.trim()});
    return _parseSources(result);
  }

  @override
  Future<ResolvedStream?> resolveStream(
    String sourceId, {
    int? ordinal,
    String quality = 'auto',
  }) async {
    final result = await _execute('resolveStream', {
      'sourceId': sourceId,
      'ordinal': ordinal,
      'quality': quality,
    });
    try {
      return _parseResolvedStream(asMap(result));
    } on FormatException {
      return null;
    }
  }

  Future<Object?> _execute(
    String operation,
    Map<String, dynamic> payload,
  ) async {
    try {
      return await manager.execute(module, operation, payload);
    } catch (_) {
      // A broken community module must look like an unavailable source and
      // must not break the built-in providers or playback UI.
      return null;
    }
  }

  List<UnifiedSource> _parseSources(Object? raw) {
    final values = raw is Map ? raw['sources'] : raw;
    if (values is! List || values.length > 100) return const [];
    final result = <UnifiedSource>[];
    final seen = <String>{};
    for (final value in values) {
      try {
        final source = _parseSource(asMap(value));
        if (seen.add(source.id)) result.add(source);
      } on FormatException {
        // Ignore one malformed result while retaining the other releases.
      }
    }
    return List.unmodifiable(result);
  }

  UnifiedSource _parseSource(Map<String, dynamic> json) {
    if (json.isEmpty) throw const FormatException('пустой источник js-модуля.');
    final id = _boundedString(json['id'], 512, 'ID источника');
    final title = _boundedString(
      json['title'] ?? json['name'],
      200,
      'название источника',
    );
    final rawEpisodes = json['episodes'];
    if (rawEpisodes != null && rawEpisodes is! List) {
      throw const FormatException('эпизоды js-источника должны быть списком.');
    }
    final episodes = <UnifiedEpisode>[];
    final seenOrdinals = <int>{};
    final episodeValues = rawEpisodes is List ? rawEpisodes : const <Object?>[];
    for (final value in episodeValues.take(500)) {
      try {
        final episode = _parseEpisode(asMap(value));
        if (seenOrdinals.add(episode.ordinal)) episodes.add(episode);
      } on FormatException {
        // A bad episode must not hide the rest of the translation.
      }
    }
    if (episodeValues.isNotEmpty && episodes.isEmpty) {
      throw const FormatException('нет корректных эпизодов js-источника.');
    }
    episodes.sort((a, b) => a.ordinal.compareTo(b.ordinal));
    final translation = json['translation'] is Map
        ? TranslationInfo.fromJson(asMap(json['translation']))
        : TranslationInfo.fromProvider(
            title: title,
            type: json['translationType'],
            language: json['language'],
            audioLanguage: json['audioLanguage'],
            subtitleLanguage: json['subtitleLanguage'],
          );
    final direct = episodes.any((episode) => episode.hasDirectStream);
    final resolvable = episodes.any((episode) => episode.canResolve);
    return UnifiedSource(
      id: id,
      providerId: module.id,
      title: title,
      subtitle: _optionalString(json['subtitle'], 300),
      logoUrl: _url(json['logoUrl']),
      episodeCount: _boundedInt(
        json['episodeCount'],
        fallback: episodes.length,
        max: 10000,
      ),
      episodes: List.unmodifiable(episodes),
      hasDirectStreams: asBool(json['hasDirectStreams']) || direct,
      requiresResolution: asBool(json['requiresResolution']) || resolvable,
      translation: translation,
    ).immutableSnapshot();
  }

  UnifiedEpisode _parseEpisode(Map<String, dynamic> json) {
    if (json.isEmpty) {
      throw const FormatException('пустой эпизод js-источника.');
    }
    final ordinal = _boundedInt(json['ordinal'], fallback: 0, max: 10000);
    if (ordinal <= 0) {
      throw const FormatException('номер эпизода js-источника неверен.');
    }
    final id = _boundedString(
      json['id'] ?? '${module.id}:$ordinal',
      512,
      'ID эпизода',
    );
    final resolverId = _optionalString(
      json['resolverId'] ?? json['resolver_id'],
      2048,
    );
    final requestedResolver = _optionalString(json['resolverSource'], 64);
    final resolverSource = resolverId == null
        ? null
        : manager.store.isBundled(module)
        ? requestedResolver ?? module.id
        : module.id;
    final direct480 = _url(json['hls480'] ?? json['hls_480']);
    final direct720 = _url(json['hls720'] ?? json['hls_720']);
    final direct1080 = _url(json['hls1080'] ?? json['hls_1080']);
    final embed = _url(json['embedUrl'] ?? json['embed_url']);
    final headers = _headers(json['streamHeaders'] ?? json['stream_headers']);
    return UnifiedEpisode(
      id: id,
      ordinal: ordinal,
      title:
          _optionalString(json['title'] ?? json['name'], 200) ??
          'серия $ordinal',
      duration: _boundedNullableInt(json['duration'], max: 24 * 60 * 60),
      posterUrl: _url(json['posterUrl'] ?? json['poster_url']),
      hls480: direct480,
      hls720: direct720,
      hls1080: direct1080,
      openingStart: _boundedNullableInt(
        json['openingStart'],
        max: 24 * 60 * 60,
      ),
      openingStop: _boundedNullableInt(json['openingStop'], max: 24 * 60 * 60),
      endingStart: _boundedNullableInt(json['endingStart'], max: 24 * 60 * 60),
      endingStop: _boundedNullableInt(json['endingStop'], max: 24 * 60 * 60),
      embedUrl: embed,
      embedLabel: _optionalString(json['embedLabel'], 120),
      resolverSource: resolverSource,
      resolverId: resolverId,
      streamHeaders: headers,
      subtitles: _subtitles(json['subtitles']),
    ).immutableSnapshot();
  }

  ResolvedStream _parseResolvedStream(
    Map<String, dynamic> json, {
    bool includeVariants = true,
  }) {
    final url = _url(json['url']);
    if (url == null) {
      throw const FormatException('поток js-источника не содержит url.');
    }
    final variants = <String, ResolvedStream>{};
    final rawVariants = json['variants'];
    if (includeVariants && rawVariants is Map && rawVariants.length <= 20) {
      for (final entry in rawVariants.entries) {
        final quality = entry.key;
        if (quality is! String ||
            quality.isEmpty ||
            quality.length > 20 ||
            entry.value is! Map) {
          continue;
        }
        try {
          variants[quality] = _parseResolvedStream(
            asMap(entry.value),
            includeVariants: false,
          );
        } on FormatException {
          // Ignore one malformed quality variant.
        }
      }
    }
    return ResolvedStream(
      url: url,
      headers: _headers(json['headers']),
      kind: StreamKind.fromWire(_optionalString(json['kind'], 20)),
      quality: _optionalString(json['quality'], 20),
      variants: Map.unmodifiable(variants),
      subtitles: _subtitles(json['subtitles']),
    ).immutableSnapshot();
  }

  List<SubtitleSource> _subtitles(Object? raw) {
    if (raw is! List || raw.length > 20) return const [];
    final result = <SubtitleSource>[];
    for (final value in raw) {
      final json = asMap(value);
      final url = _url(json['url']);
      if (url == null) continue;
      result.add(
        SubtitleSource(
          url: url,
          title: _optionalString(json['title'], 120) ?? 'субтитры',
          language: MediaLanguage.parse(json['language']),
          headers: _headers(json['headers']),
        ),
      );
    }
    return List.unmodifiable(result);
  }

  Map<String, String> _headers(Object? raw) {
    final values = asStringMap(raw);
    if (values.length > 20) {
      throw const FormatException('слишком много заголовков потока.');
    }
    final result = <String, String>{};
    for (final entry in values.entries) {
      final name = entry.key.trim();
      final value = entry.value.trim();
      if (!RegExp(r'^[a-zA-Z0-9!#$%&*+.^_`|~-]+$').hasMatch(name) ||
          name.length > 100 ||
          value.length > 4096 ||
          value.contains(RegExp(r'[\r\n\x00]'))) {
        throw const FormatException('заголовок потока js-источника неверен.');
      }
      result[name] = value;
    }
    return Map.unmodifiable(result);
  }

  String? _url(Object? value) {
    final text = _optionalString(value, 4096);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.userInfo.isNotEmpty) {
      throw FormatException('url js-источника неверен: $text');
    }
    return uri.toString();
  }

  String _boundedString(Object? value, int max, String label) {
    final text = asString(value);
    if (text == null || text.length > max) {
      throw FormatException('$label js-источника неверно.');
    }
    return text;
  }

  String? _optionalString(Object? value, int max) {
    final text = asString(value);
    return text == null || text.length > max ? null : text;
  }

  int _boundedInt(Object? value, {required int fallback, required int max}) {
    final number = asInt(value) ?? fallback;
    return number < 0 || number > max ? fallback : number;
  }

  int? _boundedNullableInt(Object? value, {required int max}) {
    final number = asInt(value);
    return number == null || number < 0 || number > max ? null : number;
  }
}

/// Coordinates trust, rate limiting and the executor for installed modules.
class JsSourceModuleManager {
  JsSourceModuleManager({required this.store, SourceModuleExecutor? executor})
    : executor = executor ?? createSourceModuleExecutor();

  final SourceModuleStore store;
  final SourceModuleExecutor executor;
  SourceModuleTrustPrompt? trustPrompt;
  final _limiters = <String, SourceModuleRateLimiter>{};
  final _trustRequests = <String, Future<bool>>{};
  Future<void> _promptQueue = Future.value();

  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
  ) async {
    if (!await _isTrusted(module) || !store.isCurrent(module)) return null;
    final limiter = _limiters.putIfAbsent(
      module.id,
      SourceModuleRateLimiter.new,
    );
    final client = SourceModuleHttpClient(
      module: module,
      rateLimiter: limiter,
      requestLimit: store.isBundled(module) ? 64 : 12,
    );
    // Adapters may catch transport errors to try a title alias or mirror.
    // Report those errors only if no fallback supplied a usable result.
    Object? failure;
    Future<Map<String, dynamic>> request(Object? raw) async {
      try {
        final response = await client.request(raw);
        final status = response['status'] as int;
        final body = response['text'] as String;
        if (_browserCheck.hasMatch(body.substring(0, body.length.clamp(0, 4096)))) {
          failure = const ApiException('сайт требует проверку браузера.');
        } else if (status >= 400 && status != 404) {
          failure = ApiException(
            'сервер ответил http $status.',
            statusCode: status,
          );
        }
        return response;
      } catch (error) {
        failure = error is TimeoutException || error is FormatException
            ? error
            : const ApiException('нет соединения с сервером.');
        rethrow;
      }
    }

    try {
      final discovery = operation == 'findSources';
      final Object? result;
      try {
        result = await executor.execute(
          module,
          operation,
          payload,
          discovery ? request : client.request,
        );
      } on FormatException {
        if (failure != null) throw failure!;
        rethrow;
      }
      if (!store.isCurrent(module)) return null;
      final rows = result is Map ? result['sources'] : result;
      if (failure != null && (rows == null || rows is List && rows.isEmpty)) {
        throw failure!;
      }
      return result;
    } finally {
      client.close();
    }
  }

  static final _browserCheck = RegExp(
    r'<title[^>]*>\s*(?:checking your browser|just a moment|проверка (?:вашего )?браузера|проверяем (?:ваш )?браузер)',
    caseSensitive: false,
  );

  Future<bool> _isTrusted(SourceModule module) async {
    final saved = await store.trustFor(module);
    if (saved != null) return saved;
    final key = '${module.id}:${module.fingerprint}';
    final pending = _trustRequests[key];
    if (pending != null) return pending;
    // A details page may discover several new modules at once. Don't stack
    // multiple dialogs or let their decisions overwrite each other.
    final request = _promptQueue.then((_) => _askAndSave(module));
    _promptQueue = request.then<void>((_) {});
    _trustRequests[key] = request;
    try {
      return await request;
    } finally {
      _trustRequests.remove(key);
    }
  }

  Future<bool> _askAndSave(SourceModule module) async {
    final prompt = trustPrompt;
    if (prompt == null || !store.isCurrent(module)) return false;
    try {
      final allowed = await prompt(module);
      if (!store.isCurrent(module)) return false;
      await store.saveTrust(module, allowed);
      return allowed;
    } catch (_) {
      return false;
    }
  }
}
