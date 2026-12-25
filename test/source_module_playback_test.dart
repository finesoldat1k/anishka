import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/mappers/anime_model_mapper.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/source_module_runtime.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpQuickJs();

  test(
    'details prefetch to playback uses all eight bundled JS sources',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final directory = await Directory.systemTemp.createTemp(
        'anishka-playback-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final storage = await AppStorage.open(
        prefs,
        files: NativeAppDataFiles(directory.path),
      );
      addTearDown(storage.config.dispose);
      addTearDown(storage.themes.dispose);
      addTearDown(storage.sourceModules.dispose);
      final services = AppServices(
        prefs: prefs,
        metadataProviders: const [],
        sourceModules: storage.sourceModules,
        sourceExecutor: runtimeExecutor(),
      );
      addTearDown(services.dispose);
      final requests = <Uri>[];
      await http.runWithClient(
        () async {
          final repository = services.repository;
          await repository.prefetchAnimeSources(42, titleHint: 'тест');
          final count = requests.length;
          final sources = await repository.findSourcesByShikimoriId(42);
          expect(
            requests,
            hasLength(count),
            reason: 'reuse the prefetched tracks',
          );
          const expected = {
            'anilibria': 'anilibria.m3u8',
            'yani': 'kodik.m3u8',
            'kodik': 'kodik.m3u8',
            'hdrezka': 'hdrezka.m3u8',
            'animevost': 'animevost.mp4',
            'sameband': 'sameband.mp4',
            'anilibme': 'anilibme.mp4',
            'sibnet': 'sibnet.mp4',
          };
          expect(sources.map((source) => source.providerId), expected.keys);
          for (final source in sources) {
            final episode = const AnimeModelMapper().toEpisode(
              source.episodes.single,
            );
            if (source.providerId == 'yani') {
              expect(episode.resolverSource, 'kodik');
            }
            final stream = await repository.resolveStreamDetailed(
              episode,
              quality: '720',
            );
            expect(
              stream?.url,
              'https://cdn.example/${expected[source.providerId]}',
              reason: source.providerId,
            );
            expect(stream?.isPlayable, isTrue);
          }

          // Replace a previously trusted file while the old repository is
          // still open. Both its cached tracks and resolved URL must change.
          final beforeEdit = requests.length;
          final prompts = <String>[];
          services.setSourceModuleTrustPrompt((module) async {
            prompts.add(module.id);
            return true;
          });
          await storage.sourceModules.files.writeAtomic(
            'sources/anishka/kodik.js',
            '''
            module.exports = {
              findSources() {
                return [{ id: 'replacement', title: 'updated', episodes: [{ ordinal: 1, resolverId: 'new' }] }];
              },
              resolveStream() { return { url: 'https://cdn.example/new.mp4' }; }
            };
          ''',
          );
          await services.reloadSourcePackages();
          final updated = await repository.findSourcesByShikimoriId(42);
          expect(updated.map((source) => source.providerId), expected.keys);
          expect(
            updated.firstWhere((item) => item.providerId == 'kodik').title,
            'updated',
          );
          final oldEpisode = const AnimeModelMapper().toEpisode(
            sources
                .firstWhere((item) => item.providerId == 'kodik')
                .episodes
                .single,
          );
          expect(
            (await repository.resolveStreamDetailed(
              oldEpisode,
              quality: '720',
            ))?.url,
            'https://cdn.example/new.mp4',
          );
          expect(prompts, ['kodik']);
          expect(
            requests,
            hasLength(beforeEdit),
            reason: 'unchanged sources remain cached',
          );
        },
        () => MockClient((request) async {
          requests.add(request.url);
          final body = _fixture(request);
          return http.Response.bytes(utf8.encode(body), 200);
        }),
      );
      expect(
        requests.where((uri) => uri.path == '/anime/7/videos'),
        hasLength(2),
      );
    },
    skip: skipQuickJs,
  );
}

// These replies go through the production allowlist, HTTP decoder, QuickJS,
// provider parser and stream resolver. No external API is contacted.
String _fixture(http.Request request) {
  final uri = request.url;
  return switch ((uri.host, uri.path)) {
    ('anilibria.top', '/api/v1/anime/catalog/releases') =>
      '{"data":[{"id":9,"shikimori":{"id":42}}]}',
    ('anilibria.top', '/api/v1/anime/releases/9') => '{"id":9,"episodes":[{"ordinal":1,"hls_720":"https://cdn.example/anilibria.m3u8"}]}',
    ('api.yani.tv', '/anime') =>
      '{"response":[{"anime_id":7,"remote_ids":{"shikimori_id":42}}]}',
    ('api.yani.tv', '/anime/7') =>
      '<html>screenshots temporarily unavailable</html>',
    ('api.yani.tv', '/anime/7/videos') =>
      '''{"response":[
      {"number":1,"iframe_url":"//kodikplayer.com/serial/1","data":{"player":"kodik","dubbing":"команда"}},
      {"number":1,"iframe_url":"//video.sibnet.ru/shell.php?videoid=22","data":{"player":"sibnet","dubbing":"команда"}}
    ]}''',
    ('video.sibnet.ru', '/search.php') => '',
    ('video.sibnet.ru', '/shell.php') =>
      'player.src([{src: "https://cdn.example/sibnet.mp4"}]);',
    ('kodik-api.com', '/search') => '{"results":[{"id":"serial-1","link":"//kodik.info/serial/1","type":"anime-serial","last_episode":1,"screenshots":["//cdn.example/1.jpg"]}]}',
    ('kodik.info' || 'kodikplayer.com', '/serial/1') =>
      "vInfo.type='serial'; vInfo.hash='h'; vInfo.id='1';",
    ('kodik.info' || 'kodikplayer.com', '/ftor') =>
      '{"links":{"720":[{"src":"https://cdn.example/kodik.m3u8"}]}}',
    ('api.animevost.org', '/v1/search') =>
      '{"data":[{"id":27,"title":"тест"}]}',
    ('api.animevost.org', '/v1/playlist') =>
      '[{"hd":"https://cdn.example/animevost.mp4"}]',
    ('sameband.studio', '/index.php') => '<div class="col-auto"><a href="/watch" class="poster" title="тест"></a></div>',
    ('sameband.studio', '/watch') =>
      '<h1>тест</h1><iframe src="/frame"></iframe>',
    ('sameband.studio', '/frame') => 'new Playerjs({file:"/playlist"})',
    ('sameband.studio', '/playlist') =>
      '[{"file":"[720p]https://cdn.example/sameband.mp4"}]',
    ('api.cdnlibs.org', '/api/anime') =>
      '{"data":[{"slug_url":"test-19","rus_name":"тест"}]}',
    ('api.cdnlibs.org', '/api/episodes') => '{"data":[{"id":15,"number":1}]}',
    ('api.cdnlibs.org', '/api/episodes/15') =>
      '''{"data":{"players":[{
      "player":"animelib","video":{"quality":[{"quality":720,"href":"https://cdn.example/anilibme.mp4"}]}
    }]}}''',
    ('hdrezka-home.tv', '/search/') => '<div class="b-content__inline_item"><div class="b-content__inline_item-link"><a href="/watch">тест</a></div></div>',
    ('hdrezka-home.tv', '/watch') => '<div class="b-post__title"><h1>тест</h1></div><script>initCDNMoviesEvents(3,4)</script>',
    ('hdrezka-home.tv', '/ajax/get_cdn_series/') =>
      '{"success":true,"url":"[720p]https://cdn.example/hdrezka.m3u8"}',
    _ => throw StateError('Unexpected request: $uri'),
  };
}
