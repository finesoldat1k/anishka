import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/data/api/sources/embed/embed_resolver.dart';
import 'package:anishka/data/api/sources/embed/sibnet_resolver.dart';
import 'package:anishka/data/api/sources/sibnet.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Sibnet keeps the matching anime, studios and only Sibnet episodes',
    () async {
      final adapter = _Adapter();
      final provider = Sibnet(dio: _dio(adapter), siteDio: _dio(adapter));
      final sources = await provider.findSources(
        40748,
        queries: ['Магическая битва'],
      );
      expect(sources, hasLength(2));
      expect(
        sources!.map((source) => source.title),
        containsAll(['Студия А', 'Студия Б']),
      );
      expect(sources.every((source) => source.providerId == 'sibnet'), isTrue);
      final studio = sources.firstWhere((source) => source.title == 'Студия А');
      expect(studio.episodes.map((episode) => episode.ordinal), [1, 3]);
      expect(studio.episodes.first.duration, 1440);
      expect(studio.episodes.first.resolverSource, 'sibnet');
      expect(
        studio.episodes.first.resolverId,
        'https://video.sibnet.ru/shell.php?videoid=123',
      );
      expect(
        studio.episodes.every(
          (episode) => !episode.hasDirectStream && episode.canResolve,
        ),
        isTrue,
      );
      expect(adapter.animeIds.toSet(), {'101'});

      final refreshed = await provider.getSource(studio.id);
      expect(refreshed!.episodes.map((episode) => episode.ordinal), [1, 3]);
      expect(refreshed.id, studio.id);
      expect(await provider.getSource('yani:101:invalid'), isNull);
    },
  );

  test('Sibnet does not substitute Kodik when its mirror is absent', () async {
    final adapter = _Adapter(sibnetAvailable: false);
    final provider = Sibnet(dio: _dio(adapter), siteDio: _dio(adapter));
    expect(
      await provider.findSources(40748, queries: ['Магическая битва']),
      isEmpty,
    );
  });

  test(
    'registered Sibnet resolver returns the MP4 and playback headers',
    () async {
      SharedPreferences.setMockInitialValues({});
      final dio = _dio(_Adapter());
      final services = AppServices(
        prefs: await SharedPreferences.getInstance(),
        sourceProviders: [Sibnet(dio: dio, siteDio: dio)],
        embedResolvers: EmbedResolverRegistry([SibnetResolver(dio: dio)]),
      );
      addTearDown(services.dispose);
      expect(services.isSourceEnabled('sibnet'), isTrue);
      final stream = await services.resolveStreamDetailed(
        AnimeEpisode.fromJson({
          'id': 'sibnet:1',
          'ordinal': 1,
          'resolver_source': 'sibnet',
          'resolver_id': 'https://video.sibnet.ru/shell.php?videoid=123',
        }),
      );
      expect(stream, isNotNull);
      expect(
        stream!.url,
        'https://video.sibnet.ru/v/episode.mp4?token=test&quality=720',
      );
      expect(
        stream.headers['Referer'],
        'https://video.sibnet.ru/shell.php?videoid=123',
      );
      expect(stream.headers['User-Agent'], isNotEmpty);
    },
  );

  test('Sibnet matches its own domains and preserves signed MP4 URLs', () {
    expect(
      SibnetResolver.isSibnetUrl('https://video.sibnet.ru/shell.php?videoid=1'),
      isTrue,
    );
    expect(
      SibnetResolver.isSibnetUrl('https://video.sibnet.ru.evil.com/1'),
      isFalse,
    );
    expect(SibnetResolver.isSibnetUrl('https://not-sibnet.ru/1'), isFalse);
    expect(
      SibnetResolver.parseVideoPath(
        r'''src: "https:\/\/cdn.sibnet.ru\/video.mp4?token=123&amp;q=720"''',
      ),
      'https://cdn.sibnet.ru/video.mp4?token=123&q=720',
    );
  });
}

Dio _dio(HttpClientAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'https://api.yani.tv'))
      ..httpClientAdapter = adapter;

class _Adapter implements HttpClientAdapter {
  _Adapter({this.sibnetAvailable = true});
  final bool sibnetAvailable;
  final List<String> animeIds = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.host == 'video.sibnet.ru') {
      return ResponseBody.fromString(
        '''player.src([{src: "/v/episode.mp4?token=test&quality=720"}]);''',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      );
    }
    Object data;
    if (options.uri.path == '/anime') {
      data = [
        {
          'anime_id': 999,
          'title': 'Другой сезон',
          'remote_ids': {'shikimori_id': 999},
        },
        {
          'anime_id': 101,
          'title': 'Магическая битва',
          'remote_ids': {'shikimori_id': 40748},
        },
      ];
    } else if (options.uri.path == '/anime/101/videos') {
      animeIds.add('101');
      Map<String, Object> video(int number, String host, String studio) => {
        'number': '$number',
        'duration': 1440,
        'iframe_url': 'https://$host/shell.php?videoid=123',
        'data': {
          'dubbing': studio,
          'player': host.contains('sibnet') ? 'Sibnet' : 'Kodik',
        },
      };
      data = [
        video(1, 'kodikplayer.com', 'Студия А'),
        video(2, 'kodikplayer.com', 'Студия А'),
        if (sibnetAvailable) ...[
          video(3, 'video.sibnet.ru', 'Студия А'),
          video(1, 'video.sibnet.ru', 'Студия А'),
          video(1, 'video.sibnet.ru', 'Студия Б'),
          video(4, 'video.sibnet.ru.evil.com', 'Студия А'),
        ],
      ];
    } else if (options.uri.path == '/anime/101') {
      animeIds.add('101');
      data = {'title': 'Магическая битва'};
    } else {
      return ResponseBody.fromString('', 404);
    }
    return ResponseBody.fromString(
      jsonEncode({'response': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
