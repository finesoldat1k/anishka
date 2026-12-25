import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/api/sources/embed/embed_http.dart';
import 'package:anishka/data/api/sources/embed/sibnet_resolver.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/api/sources/yani.dart';
import 'package:anishka/utils/windows1251.dart';
import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

/// Searches Sibnet itself as well as the Shikimori-mapped mirrors in Yani.
/// Direct results must match a title and season; uploads are kept in separate
/// tracks by studio/uploader. Signed MP4 URLs are resolved only on playback.
class Sibnet extends Yani {
  Sibnet({super.dio, Dio? siteDio})
    : _siteDio = siteDio ?? createEmbedDio(baseUrl: baseUrl);

  static const baseUrl = 'https://video.sibnet.ru';
  static const _legacyEncoding = Windows1251Codec(allowInvalid: true);
  final Dio _siteDio;

  @override
  String get id => 'sibnet';

  @override
  String get displayName => 'sibnet';

  @override
  bool acceptsPlayerUrl(String url) => SibnetResolver.isSibnetUrl(url);

  @override
  Future<bool> checkHealth() async {
    final page = await _searchPage('Naruto', 1, const Duration(seconds: 7));
    return page != null && _parseVideos(page).isNotEmpty;
  }

  @override
  Future<List<UnifiedSource>> findByShikimoriId(
    int shikimoriId, {
    String? nameHint,
  }) async => await findSources(shikimoriId, queries: [?nameHint]) ?? const [];

  @override
  Future<List<UnifiedSource>> search(String query) => _findDirect([query]);

  @override
  Future<List<UnifiedSource>?> findSources(
    int shikimoriId, {
    required List<String> queries,
  }) async {
    // Keep both paths independent: a slow/unavailable index must not discard
    // working direct results at the repository's 20-second deadline.
    final indexedFuture = super
        .findSources(shikimoriId, queries: queries)
        .timeout(const Duration(seconds: 14), onTimeout: () => const [])
        .catchError((Object _) => <UnifiedSource>[]);
    final directFuture = _findDirect(queries)
        .catchError((Object _) => <UnifiedSource>[]);
    final indexed = await indexedFuture ?? const <UnifiedSource>[];
    final direct = await directFuture;
    final knownVideos = {
      for (final source in indexed)
        for (final episode in source.episodes)
          if (_videoId(episode.embedUrl ?? '') case final String videoId)
            videoId,
    };
    final sources = [...indexed];
    for (final source in direct) {
      final episodes = source.episodes
          .where(
            (episode) =>
                !knownVideos.contains(_videoId(episode.embedUrl ?? '')),
          )
          .toList();
      if (episodes.isNotEmpty) {
        sources.add(
          source.copyWith(episodes: episodes, episodeCount: episodes.length),
        );
      }
    }
    return sources;
  }

  @override
  Future<UnifiedSource?> getSource(String sourceId) async {
    if (!sourceId.startsWith('sibnet:direct:')) {
      return super.getSource(sourceId);
    }
    try {
      final payload = jsonDecode(
        utf8.decode(
          base64Url.decode(base64Url.normalize(sourceId.substring(14))),
        ),
      );
      if (payload is! Map || payload['queries'] is! List) return null;
      final queries = (payload['queries'] as List).whereType<String>().toList();
      if (queries.isEmpty || queries.length > 3) return null;
      final sources = await _findDirect(queries);
      return sources.where((source) => source.id == sourceId).firstOrNull;
    } catch (_) {
      return null;
    }
  }

  Future<List<UnifiedSource>> _findDirect(List<String> queries) async {
    final titles = queries
        .map((query) => query.trim())
        .where((query) => query.isNotEmpty)
        .toSet()
        .take(3)
        .toList();
    if (titles.isEmpty) return const [];
    final deadline = DateTime.now().add(const Duration(seconds: 14));
    final results = await Future.wait(
      titles.map((query) => _searchVideos(query, deadline)),
    );
    final tracks = <String, Map<int, _SibnetEpisode>>{};
    final videoIds = <String>{};
    for (final videos in results) {
      for (final video in videos) {
        final match = titles
            .map(video.match)
            .whereType<_SibnetEpisode>()
            .firstOrNull;
        if (match == null || !videoIds.add(video.id)) continue;
        tracks
            .putIfAbsent(match.track, () => <int, _SibnetEpisode>{})
            .putIfAbsent(match.ordinal, () => match);
      }
    }
    return [
      for (final entry in tracks.entries)
        _buildDirectSource(titles, entry.key, entry.value.values.toList()),
    ]..sort((a, b) => a.title.compareTo(b.title));
  }

  Future<List<_SibnetVideo>> _searchVideos(
    String query,
    DateTime deadline,
  ) async {
    final videos = <_SibnetVideo>[];
    String? nextUrl;
    final visited = <String>{};
    for (var page = 1; page <= 8; page++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      final document = await _searchPage(query, page, remaining, url: nextUrl);
      if (document == null) break;
      videos.addAll(_parseVideos(document));
      nextUrl = null;
      for (final link in document.querySelectorAll('a[href]')) {
        final uri = Uri.tryParse(
          absoluteUrl(link.attributes['href'], base: '$baseUrl/search.php') ??
              '',
        );
        if (uri?.host != 'video.sibnet.ru' || uri?.path != '/search.php') {
          continue;
        }
        final Map<String, String> params;
        try {
          params = Uri.splitQueryString(uri!.query, encoding: _legacyEncoding);
        } on FormatException {
          continue;
        }
        final number = int.tryParse(params['page'] ?? params['p'] ?? '');
        if ((number == page + 1 || link.attributes['rel'] == 'next') &&
            (params['text'] ?? query) == query &&
            visited.add(uri.toString())) {
          nextUrl = uri.toString();
          break;
        }
      }
      if (nextUrl == null) break;
    }
    return videos;
  }

  Future<Document?> _searchPage(
    String query,
    int page,
    Duration timeout, {
    String? url,
  }) async {
    final cancel = CancelToken();
    try {
      // Sibnet's form and PHP search use Windows-1251, including query bytes.
      // Supplying Dio queryParameters would encode Cyrillic as UTF-8 instead.
      final text = Uri.encodeQueryComponent(
        query,
        encoding: const Windows1251Codec(),
      );
      final response = await _siteDio
          .get<List<int>>(
            url ??
                '$baseUrl/search.php?text=$text&panel=open&inname=1&intext=1&inkeyw=1&inalbom=0${page > 1 ? '&page=$page' : ''}',
            cancelToken: cancel,
            options: Options(
              responseType: ResponseType.bytes,
              headers: {'Referer': '$baseUrl/'},
            ),
          )
          .timeout(timeout);
      final bytes = response.data ?? const <int>[];
      if (response.statusCode != 200 || bytes.isEmpty) {
        return null;
      }
      final declaration =
          '${response.headers.value('content-type')} '
                  '${latin1.decode(bytes.take(2048).toList())}'
              .toLowerCase();
      String body;
      if (declaration.contains('windows-1251') ||
          declaration.contains('cp1251')) {
        body = _legacyEncoding.decode(bytes);
      } else {
        try {
          body = utf8.decode(bytes);
        } on FormatException {
          body = _legacyEncoding.decode(bytes);
        }
      }
      return html_parser.parse(body);
    } catch (_) {
      return null;
    } finally {
      if (!cancel.isCancelled) cancel.cancel('search completed');
    }
  }

  static List<_SibnetVideo> _parseVideos(Document document) {
    final videos = <String, _SibnetVideo>{};
    for (final link in document.querySelectorAll('a[href]')) {
      final url = absoluteUrl(link.attributes['href'], base: baseUrl);
      final videoId = _videoId(url ?? '');
      if (videoId == null) continue;
      final image = link.querySelector('img');
      final title =
          (link.attributes['title'] ?? image?.attributes['alt'] ?? link.text)
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
      if (title.isEmpty) continue;
      // A card can have separate thumbnail/title links. Find their shared
      // container without ever picking the author of a neighbouring upload.
      var card = link;
      for (var depth = 0; depth < 5; depth++) {
        final parent = card.parent;
        if (parent == null || parent.localName == 'body') break;
        final ids = parent
            .querySelectorAll('a[href]')
            .map(
              (item) => _videoId(
                absoluteUrl(item.attributes['href'], base: baseUrl) ?? '',
              ),
            )
            .whereType<String>()
            .toSet();
        if (ids.length != 1) break;
        card = parent;
      }
      final author = card.querySelectorAll('a[href]').where((item) {
        final uri = Uri.tryParse(
          absoluteUrl(item.attributes['href'], base: baseUrl) ?? '',
        );
        return uri?.host == 'video.sibnet.ru' &&
            RegExp(r'^/(?:users?\d|users?(?:\.php|/))').hasMatch(uri!.path);
      }).firstOrNull;
      final previous = videos[videoId];
      final poster = image ?? card.querySelector('img');
      if (previous != null && previous.title.length >= title.length) continue;
      videos[videoId] = _SibnetVideo(
        id: videoId,
        title: title,
        poster: absoluteUrl(
          poster?.attributes['data-src'] ?? poster?.attributes['src'],
          base: baseUrl,
        ),
        author: author?.text.trim(),
        authorUrl: absoluteUrl(author?.attributes['href'], base: baseUrl),
      );
    }
    return videos.values.toList();
  }

  static String? _videoId(String value) {
    if (!SibnetResolver.isSibnetUrl(value)) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host != 'video.sibnet.ru') return null;
    final pathId = RegExp(r'(?:^|/)video(\d+)(?:[-/]|$)')
        .firstMatch(uri.path)
        ?.group(1);
    final id =
        pathId ??
        (['/shell.php', '/video.php'].contains(uri.path)
            ? uri.queryParameters['videoid']
            : null);
    return id != null && (int.tryParse(id) ?? 0) > 0 ? id : null;
  }

  static UnifiedSource _buildDirectSource(
    List<String> queries,
    String track,
    List<_SibnetEpisode> matches,
  ) {
    matches.sort((a, b) => a.ordinal.compareTo(b.ordinal));
    final first = matches.first.video;
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({'queries': queries, 'track': track})))
        .replaceAll('=', '');
    return UnifiedSource(
      id: 'sibnet:direct:$payload',
      providerId: 'sibnet',
      title: first.studio ?? 'sibnet',
      subtitle: [
        'sibnet',
        if (first.author?.isNotEmpty == true) 'загрузил ${first.author}',
      ].join(' · '),
      episodeCount: matches.length,
      episodes: [
        for (final match in matches)
          UnifiedEpisode(
            id: 'sibnet:video:${match.video.id}',
            ordinal: match.ordinal,
            title: 'серия ${match.ordinal}',
            posterUrl: match.video.poster,
            embedUrl: '$baseUrl/shell.php?videoid=${match.video.id}',
            embedLabel: 'sibnet',
            resolverSource: 'sibnet',
            resolverId: '$baseUrl/shell.php?videoid=${match.video.id}',
          ),
      ],
      requiresResolution: true,
    );
  }
}

class _SibnetVideo {
  const _SibnetVideo({
    required this.id,
    required this.title,
    this.poster,
    this.author,
    this.authorUrl,
  });

  final String id;
  final String title;
  final String? poster;
  final String? author;
  final String? authorUrl;

  static final _brackets = RegExp(r'\[([^\]]+)\]|\(([^)]+)\)');
  static final _season = RegExp(
    r'(?:сезон|season)\s*(\d+)|(\d+)\s*(?:сезон|season)|\bs(\d+)\s*e\d+',
    caseSensitive: false,
  );
  static final _episode = RegExp(
    r'(?:серия|серии|сер\.?|эпизод|episode|ep\.?)\s*[№#]?\s*(\d+)'
    r'|(\d+)\s*(?:серия|серии|сер\.?|эпизод|episode)(?=$|[^a-zа-я])'
    r'|\bs\d+\s*e(\d+)\b',
    caseSensitive: false,
  );
  static final _extras = RegExp(
    r'\b(?:trailer|teaser|preview|amv|opening|ending)\b'
    r'|трейлер|тизер|превью|анонс|обзор|реакци|нарезк|опенинг|эндинг',
    caseSensitive: false,
  );
  static final _technical = RegExp(
    r'^(?:\d{3,4}p?|hd|full\s*hd|fhd|uhd|4k|rus|ru|ru sub|sub|tv|'
    r'рус|субтитры|русская озвучка|озвучка|дубляж|фильм|movie)$',
    caseSensitive: false,
  );

  String? get studio {
    for (final match in _brackets.allMatches(title)) {
      final text = (match.group(1) ?? match.group(2)!).trim();
      if (_technical.hasMatch(text) ||
          _season.hasMatch(text) ||
          _episode.hasMatch(text)) {
        continue;
      }
      return text;
    }
    return RegExp(
      r'(?:озвучка|дубляж)\s*[:\-]?\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(title)?.group(1)?.trim();
  }

  _SibnetEpisode? match(String query) {
    if (_extras.hasMatch(title)) return null;
    var name = title.replaceAllMapped(_brackets, (match) {
      final text = match.group(1) ?? match.group(2)!;
      return _season.hasMatch(text) || _episode.hasMatch(text)
          ? ' $text '
          : ' ';
    }).trim();
    final episode = _episode.firstMatch(name);
    final season = _season.firstMatch(name);
    final targetSeason = _season.firstMatch(query);
    int seasonNumber(RegExpMatch? value, String text) {
      if (value != null) {
        return int.tryParse(
              value.groups([1, 2, 3]).whereType<String>().first,
            ) ??
            1;
      }
      return int.tryParse(
            RegExp(r'\s(\d{1,2})$').firstMatch(text)?.group(1) ?? '',
          ) ??
          1;
    }

    int? ordinal;
    if (episode != null) {
      ordinal = int.tryParse(
        episode.groups([1, 2, 3]).whereType<String>().first,
      );
      name = name.replaceAll(_episode, ' ');
    } else {
      final trailing = RegExp(r'\s[-–:]?\s*(\d{1,3})\s*$').firstMatch(name);
      if (trailing != null && season == null) {
        ordinal = int.tryParse(trailing.group(1)!);
        name = name.substring(0, trailing.start);
      } else if (RegExp(
        r'фильм|\bmovie\b',
        caseSensitive: false,
      ).hasMatch(name)) {
        ordinal = 1;
      }
    }
    if (ordinal == null || ordinal <= 0) return null;
    final wantedSeason = seasonNumber(targetSeason, query);
    final candidateSeason = seasonNumber(season, name.trim());
    if (wantedSeason != candidateSeason) return null;
    String normalize(String text) => text
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(_brackets, ' ')
        .replaceAll(_season, ' ')
        .replaceAll(
          RegExp(r'(?:озвучка|дубляж)\s*[:\-]?.*$', caseSensitive: false),
          ' ',
        )
        .replaceAll(
          RegExp(r'\b(?:\d{3,4}p|1080|720|480|hd|movie)\b|фильм'),
          ' ',
        )
        .replaceAll(RegExp(r'[^a-zа-я0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst(RegExp(r'\s\d{1,2}$'), '');
    if (normalize(name).isEmpty || normalize(name) != normalize(query)) {
      return null;
    }
    final voice = studio?.toLowerCase();
    // Without studio or uploader metadata, keep an upload separate rather than
    // accidentally joining episodes with different, unidentified voiceovers.
    final track =
        '$wantedSeason:${voice ?? ''}:${authorUrl ?? (voice == null ? id : '')}';
    return _SibnetEpisode(video: this, ordinal: ordinal, track: track);
  }
}

class _SibnetEpisode {
  const _SibnetEpisode({
    required this.video,
    required this.ordinal,
    required this.track,
  });

  final _SibnetVideo video;
  final int ordinal;
  final String track;
}
