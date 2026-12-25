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
    final result = await _execute('findSources', {
      'shikimoriId': shikimoriId,
      'queries': queries.take(8).toList(growable: false),
    });
    return result == null ? null : _parseSources(result);
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    final result = await _execute('getSource', {'sourceId': sourceId});
    final json = asMap(result);
    return json.isEmpty ? null : _parseSource(json);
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
    final json = asMap(result);
    return json.isEmpty ? null : _parseResolvedStream(json);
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
    for (final value in episodeValues) {
      final episode = _parseEpisode(asMap(value));
      if (seenOrdinals.add(episode.ordinal)) episodes.add(episode);
      if (episodes.length >= 500) break;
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

  ResolvedStream _parseResolvedStream(Map<String, dynamic> json) {
    final url = _url(json['url']);
    if (url == null) {
      throw const FormatException('поток js-источника не содержит url.');
    }
    final variants = <String, ResolvedStream>{};
    final rawVariants = json['variants'];
    if (rawVariants is Map && rawVariants.length <= 20) {
      for (final entry in rawVariants.entries) {
        if (entry.key is! String || entry.value is! Map) continue;
        try {
          variants[entry.key as String] = _parseResolvedStream(
            asMap(entry.value),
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
      if (name.isEmpty ||
          name.length > 100 ||
          value.length > 4096 ||
          value.contains('\n')) {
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

  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
  ) async {
    if (!await _isTrusted(module)) return null;
    final limiter = _limiters.putIfAbsent(
      module.id,
      SourceModuleRateLimiter.new,
    );
    final client = SourceModuleHttpClient(
      module: module,
      rateLimiter: limiter,
      requestLimit: store.isBundled(module) ? 64 : 12,
    );
    return executor.execute(module, operation, payload, client.request);
  }

  Future<bool> _isTrusted(SourceModule module) async {
    final saved = await store.trustFor(module);
    if (saved != null) return saved;
    final key = '${module.id}:${module.fingerprint}';
    final pending = _trustRequests[key];
    if (pending != null) return pending;
    final request = _askAndSave(module);
    _trustRequests[key] = request;
    try {
      return await request;
    } finally {
      _trustRequests.remove(key);
    }
  }

  Future<bool> _askAndSave(SourceModule module) async {
    final prompt = trustPrompt;
    if (prompt == null) return false;
    try {
      final allowed = await prompt(module);
      await store.saveTrust(module, allowed);
      return allowed;
    } catch (_) {
      return false;
    }
  }
}
