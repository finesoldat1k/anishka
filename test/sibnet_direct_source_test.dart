import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/core/api/sources/embed/embed_resolver.dart';
import 'package:anishka/core/api/sources/embed/sibnet_resolver.dart';
import 'package:anishka/core/api/sources/sibnet.dart';
import 'package:anishka/core/models/anime_episode.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:dio/dio.dart';
import 'package:enough_convert/windows.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'direct Sibnet works without Yani, paginates and keeps studios apart',
    () async {
      final adapter = _Adapter();
      final source = _provider(adapter);
      final sources = await source.findSources(
        40748,
        queries: ['Магическая битва'],
      );
      expect(sources, hasLength(3));
      final studio = sources!.firstWhere((item) => item.title == 'Студия А');
      expect(studio.episodes.map((episode) => episode.ordinal), [1, 2, 3]);
      expect(studio.episodeCount, 3);
      expect(studio.subtitle, contains('uploader'));
      expect(
        studio.episodes.first.posterUrl,
        'https://video.sibnet.ru/poster.jpg',
      );
      expect(
        studio.episodes.first.resolverId,
        'https://video.sibnet.ru/shell.php?videoid=201',
      );
      expect(studio.episodes.every((episode) => episode.canResolve), isTrue);
      expect(sources.where((item) => item.title == 'Студия Б'), hasLength(1));
      expect(sources.where((item) => item.title == 'sibnet'), hasLength(1));
      expect(
        adapter.requests
            .where((uri) => uri.host == 'video.sibnet.ru')
            .map((uri) => _params(uri)['page'] ?? '1'),
        ['1', '2'],
      );
      expect((await source.getSource(studio.id))!.toJson(), studio.toJson());
      expect(await source.getSource('sibnet:direct:invalid-payload'), isNull);
    },
  );

  test('Sibnet submits the real search form in Windows-1251', () async {
    final adapter = _Adapter();
    await _provider(adapter).search('Магическая битва');
    final request = adapter.requests.first;
    expect(
      request.query,
      contains('text=%CC%E0%E3%E8%F7%E5%F1%EA%E0%FF+%E1%E8%F2%E2%E0'),
    );
    expect(_params(request), {
      'text': 'Магическая битва',
      'panel': 'open',
      'inname': '1',
      'intext': '1',
      'inkeyw': '1',
      'inalbom': '0',
    });
  });

  test('UTF-8 and legacy HTML preserve Cyrillic titles and studios', () async {
    for (final adapter in [
      _Adapter(utf8Html: true),
      _Adapter(metaCharsetOnly: true),
    ]) {
      final sources = await _provider(adapter).search('Магическая битва');
      expect(
        sources
            .firstWhere((source) => source.title == 'Студия А')
            .episodes
            .map((episode) => episode.ordinal),
        [1, 2, 3],
      );
    }
  });

  test(
    'direct lookup rejects trailers, other anime and other seasons',
    () async {
      final sources = await _provider(_Adapter()).search('Магическая битва');
      final ids = sources
          .expand((source) => source.episodes)
          .map((episode) => episode.id);
      expect(
        ids,
        unorderedEquals([
          'sibnet:video:201',
          'sibnet:video:202',
          'sibnet:video:203',
          'sibnet:video:204',
          'sibnet:video:205',
        ]),
      );
      final secondSeason = await _provider(_Adapter())
          .search('Магическая битва 2');
      expect(secondSeason, hasLength(1));
      expect(secondSeason.single.episodes.single.id, 'sibnet:video:206');
      expect(await _provider(_Adapter()).search('   '), isEmpty);
    },
  );

  test('a failed later page retains episodes already found', () async {
    final sources = await _provider(_Adapter(failSecondPage: true))
        .search('Магическая битва');
    final studio = sources.firstWhere((source) => source.title == 'Студия А');
    expect(studio.episodes.map((episode) => episode.ordinal), [1, 2]);
  });

  test('direct videos supplement Yani without repeating its embeds', () async {
    final sources = await _provider(_Adapter(indexAvailable: true))
        .findSources(40748, queries: ['Магическая битва']);
    final episodes = sources!.expand((source) => source.episodes);
    expect(
      episodes.where((episode) => episode.embedUrl!.endsWith('videoid=201')),
      hasLength(1),
    );
    expect(episodes, hasLength(5));
    expect(
      sources.any((source) => source.id.startsWith('sibnet:101:')),
      isTrue,
    );
    expect(
      sources.any((source) => source.id.startsWith('sibnet:direct:')),
      isTrue,
    );
  });

  test(
    'repository and playback use direct Sibnet with Yani disabled',
    () async {
      SharedPreferences.setMockInitialValues({
        'enabled_source_providers': ['sibnet'],
      });
      final adapter = _Adapter();
      final services = AppServices(
        prefs: await SharedPreferences.getInstance(),
        metadataProviders: const [],
        sourceProviders: [_provider(adapter)],
        embedResolvers: EmbedResolverRegistry([
          SibnetResolver(dio: _dio(adapter)),
        ]),
      );
      addTearDown(services.dispose);
      expect(services.isSourceEnabled('yani'), isFalse);
      final sources = await services.repository.findSourcesByShikimoriId(
        40748,
        nameHint: 'Магическая битва',
      );
      expect(sources, hasLength(3));
      final episode = sources.first.episodes.first;
      final stream = await services.resolveStreamDetailed(
        AnimeEpisode.fromJson({
          'id': episode.id,
          'ordinal': episode.ordinal,
          'resolver_source': episode.resolverSource,
          'resolver_id': episode.resolverId,
        }),
      );
      expect(stream!.url, 'https://video.sibnet.ru/v/direct.mp4?token=test');
      expect(stream.headers['Referer'], episode.embedUrl);
      expect(stream.headers['User-Agent'], isNotEmpty);
    },
  );

  test('Sibnet health reflects its own website', () async {
    expect(await _provider(_Adapter()).checkHealth(), isTrue);
    expect(
      await _provider(_Adapter(siteBlocked: true, indexAvailable: true))
          .checkHealth(),
      isFalse,
    );
    final indexedOnly = await _provider(
      _Adapter(siteBlocked: true, indexAvailable: true),
    ).findSources(40748, queries: ['Магическая битва']);
    expect(indexedOnly, hasLength(1));
  });
}

Sibnet _provider(_Adapter adapter) =>
    Sibnet(dio: _dio(adapter), siteDio: _dio(adapter));

Dio _dio(_Adapter adapter) =>
    Dio(BaseOptions(baseUrl: 'https://api.yani.tv'))
      ..httpClientAdapter = adapter;

Map<String, String> _params(Uri uri) =>
    Uri.splitQueryString(uri.query, encoding: const Windows1251Codec());

class _Adapter implements HttpClientAdapter {
  _Adapter({
    this.indexAvailable = false,
    this.failSecondPage = false,
    this.siteBlocked = false,
    this.utf8Html = false,
    this.metaCharsetOnly = false,
  });
  final bool indexAvailable;
  final bool failSecondPage;
  final bool siteBlocked;
  final bool utf8Html;
  final bool metaCharsetOnly;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    if (options.uri.host == 'api.yani.tv') {
      if (!indexAvailable) return _html('', status: 503);
      final Object data;
      switch (options.uri.path) {
        case '/anime':
          data = [
            {
              'anime_id': 101,
              'remote_ids': {'shikimori_id': 40748},
            },
          ];
        case '/anime/101':
          data = {'title': 'Магическая битва'};
        case '/anime/101/videos':
          data = [
            {
              'number': '1',
              'iframe_url': 'https://video.sibnet.ru/shell.php?videoid=201',
              'data': {'dubbing': 'Студия А', 'player': 'Sibnet'},
            },
          ];
        default:
          return _html('', status: 404);
      }
      return ResponseBody.fromString(
        jsonEncode({'response': data}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (siteBlocked) return _html('Forbidden', status: 403);
    if (options.uri.path == '/shell.php') {
      return _html('player.src([{src: "/v/direct.mp4?token=test"}]);');
    }
    if (options.uri.path != '/search.php') return _html('', status: 404);
    final params = _params(options.uri);
    if (params['text'] == null) return _html('', status: 400);
    if (params['page'] == '2') {
      if (failSecondPage) return _html('', status: 503);
      return _html('''
        ${_video(202, 'Магическая битва - 02 [Студия А]')}
        ${_video(203, 'Магическая битва серия 3 [Студия А]')}
      ''');
    }
    return _html('''
      ${_video(202, 'Магическая битва - 02 [Студия А]')}
      ${_video(201, 'Магическая битва 1 серия [Студия А]')}
      ${_video(204, 'Магическая битва 1 серия [Студия Б]')}
      ${_video(205, 'Магическая битва 1 серия [720p]', user: 20)}
      ${_video(206, 'Магическая битва [2 сезон] 1 серия [Студия А]')}
      ${_video(207, 'Магическая битва 1 серия трейлер [Студия А]')}
      ${_video(208, 'Магическая битва фильм 0 [Студия А]')}
      ${_video(209, 'Магическая битва: Другая история 1 серия [Студия А]')}
      ${_video(210, 'Другой сериал 1 серия [Студия А]')}
      <a href="https://video.sibnet.ru.evil.com/video211-bad/">Магическая битва 4 серия</a>
      <a href="?text=${Uri.encodeQueryComponent(params['text']!, encoding: const Windows1251Codec())}&amp;page=2">2</a>
    ''');
  }

  static String _video(int id, String title, {int user = 10}) =>
      '''
    <div class="video_cell_main" title="$title" itemscope itemtype="https://schema.org/VideoObject">
      <a class="video_cell_link" href="/search/video$id-title/" itemprop="url"></a>
      <div class="preview"><a class="video_cell_link" href="/search/video$id-title/">
        <span itemprop="thumbnail"><img src="/placeholder.jpg" data-src="/poster.jpg" alt="$title"></span>
        <div class="cliptime_main"><span itemprop="duration" content="PT00H24M00S"></span>24:00</div>
      </a></div>
      <div class="text"><div itemprop="name" class="name">$title</div>
        <a href="/users/uploader$user/" class="user_login_main">uploader$user</a>
      </div>
    </div>
  ''';

  ResponseBody _html(String body, {int status = 200}) => ResponseBody.fromBytes(
    (utf8Html ? utf8 : const Windows1251Codec()).encode(
      '<meta charset="${utf8Html ? 'utf-8' : 'windows-1251'}">$body',
    ),
    status,
    headers: {
      Headers.contentTypeHeader: [
        metaCharsetOnly
            ? 'text/html'
            : 'text/html; charset=${utf8Html ? 'utf-8' : 'windows-1251'}',
      ],
    },
  );

  @override
  void close({bool force = false}) {}
}
