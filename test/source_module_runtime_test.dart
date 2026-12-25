import 'dart:async';
import 'dart:convert';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/source_module_runtime.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpQuickJs();
  test(
    'quickjs runs a module without direct network and uses the bridge',
    () async {
      final module = SourceModule(
        id: 'runtime',
        displayName: 'runtime',
        version: '1',
        hosts: const ['example.org'],
        script: '''
          module.exports = {
            async search(input) {
              const response = await api.request({ url: 'https://example.org' });
              return [{
                id: input.query,
                title: [
                  typeof fetch,
                  typeof XMLHttpRequest,
                  typeof WebSocket,
                  typeof EventSource,
                  typeof sendMessage,
                  typeof require,
                  typeof process,
                  response.text
                ].join(':')
              }];
            }
          };
        ''',
      );
      final executor = runtimeExecutor();
      var requests = 0;
      final value = await executor.execute(module, 'search', {'query': 'ok'}, (
        raw,
      ) async {
        requests++;
        expect(raw, {'url': 'https://example.org'});
        return {
          'status': 200,
          'url': 'https://example.org',
          'headers': const <String, String>{},
          'text': 'bridge',
        };
      });

      expect(value, [
        {
          'id': 'ok',
          'title': 'undefined:undefined:undefined:undefined:undefined:undefined:undefined:bridge',
        },
      ]);
      expect(requests, 1);
    },
    skip: skipQuickJs,
  );

  test(
    'bundled JS providers load and return empty searches through the bridge',
    () async {
      final manifest = jsonDecode(
        await rootBundle.loadString('assets/source_modules/manifest.json'),
      ) as Map;
      final values = manifest['modules'] as List;
      final executor = runtimeExecutor();
      for (final item in values) {
        final moduleJson = Map<String, dynamic>.from(item as Map);
        final asset = 'assets/source_modules/${moduleJson['script']}';
        final module = SourceModule.fromJson({
          ...moduleJson,
          'script': await rootBundle.loadString(asset),
        });
        final value = await executor.execute(
          module,
          'search',
          const {'query': 'тест'},
          (raw) async {
            final request = Map<String, dynamic>.from(raw as Map);
            return {
              'status': 200,
              'url': request['url'],
              'headers': const <String, String>{},
              'text': '{"data":[],"results":[],"response":[]}',
            };
          },
        );
        expect(value, isA<List<dynamic>>(), reason: module.id);
        expect(value, isEmpty, reason: module.id);
      }
    },
    skip: skipQuickJs,
  );

  test(
    'all bundled providers can start concurrently as on the details page',
    () async {
      final manifest = jsonDecode(
        await rootBundle.loadString('assets/source_modules/manifest.json'),
      ) as Map;
      final values = manifest['modules'] as List;
      final executor = runtimeExecutor();
      final results = await Future.wait(
        values.map((value) async {
          final item = Map<String, dynamic>.from(value as Map);
          final asset = 'assets/source_modules/${item['script']}';
          final module = SourceModule.fromJson({
            ...item,
            'script': await rootBundle.loadString(asset),
          });
          return executor.execute(module, 'search', const {'query': 'тест'}, (
            raw,
          ) async {
            final request = Map<String, dynamic>.from(raw as Map);
            return {
              'status': 200,
              'url': request['url'],
              'headers': const <String, String>{},
              'text': '{"data":[],"results":[],"response":[]}',
            };
          });
        }),
      );

      expect(results, hasLength(values.length));
      expect(results, everyElement(isEmpty));
    },
    skip: skipQuickJs,
  );

  test('Kodik embed streams are extracted in its JavaScript module', () async {
    final module = await _bundled('kodik');
    final target = 'https://cdn.example/720.m3u8';
    final encoded = base64Encode(ascii.encode(target))
        .replaceAllMapped(RegExp('[a-z]', caseSensitive: false), (match) {
          final letter = match[0]!;
          final base = letter.codeUnitAt(0) <= 90 ? 65 : 97;
          return String.fromCharCode(
            (letter.codeUnitAt(0) - base + 8) % 26 + base,
          );
        });
    final requests = <Map<String, dynamic>>[];
    final result = await runtimeExecutor().execute(
      module,
      'resolveStream',
      const {'sourceId': 'https://kodik.info/serial/1', 'quality': '720'},
      (raw) async {
        final request = Map<String, dynamic>.from(raw as Map);
        requests.add(request);
        if (request['method'] == 'POST') {
          return {
            'status': 200,
            'url': request['url'],
            'headers': const <String, String>{},
            'text': jsonEncode({
              'links': {
                '720': [
                  {'src': encoded},
                ],
              },
            }),
          };
        }
        return {
          'status': 200,
          'url': request['url'],
          'headers': const <String, String>{},
          'text': "var domain='kodik.info'; vInfo.type='serial'; vInfo.hash='h'; vInfo.id='1';",
        };
      },
    );

    expect(result, isA<Map>());
    expect((result as Map)['url'], target);
    expect(result['kind'], 'hls');
    expect(requests, hasLength(2));
    expect(requests.last['url'], 'https://kodik.info/ftor');
  }, skip: skipQuickJs);

  test('Sibnet embeds are extracted in the Sibnet JavaScript module', () async {
    final module = await _bundled('sibnet');
    final result = await runtimeExecutor().execute(
      module,
      'resolveStream',
      const {
        'sourceId': 'https://video.sibnet.ru/shell.php?videoid=123',
        'quality': 'auto',
      },
      (raw) async {
        final request = Map<String, dynamic>.from(raw as Map);
        return {
          'status': 200,
          'url': request['url'],
          'headers': const <String, String>{},
          'text': 'player.src([{src: "/v/episode.mp4?token=test"}]);',
        };
      },
    );

    expect(result, isA<Map>());
    expect(
      (result as Map)['url'],
      'https://video.sibnet.ru/v/episode.mp4?token=test',
    );
    expect(result['kind'], 'mp4');
  }, skip: skipQuickJs);

  test(
    'HDRezka streams are extracted in the HDRezka JavaScript module',
    () async {
      final module = await _bundled('hdrezka');
      final result = await runtimeExecutor().execute(
        module,
        'resolveStream',
        const {
          'sourceId':
              'hdrezka|https%3A%2F%2Fhdrezka-home.tv%2Fwatch%2F1|7|3|99|1|2|0',
          'quality': '720',
        },
        (raw) async {
          final request = Map<String, dynamic>.from(raw as Map);
          return {
            'status': 200,
            'url': request['url'],
            'headers': const <String, String>{},
            'text': jsonEncode({
              'success': true,
              'url': '[720p]https://cdn.example/720.m3u8 or https://cdn.example/720.mp4',
              'subtitle': '[русские]https://cdn.example/subtitles.vtt',
            }),
          };
        },
      );

      expect(result, isA<Map>());
      expect((result as Map)['url'], 'https://cdn.example/720.m3u8');
      expect(result['kind'], 'hls');
      expect(result['subtitles'], hasLength(1));
    },
    skip: skipQuickJs,
  );

  test('Yani routes CDNVideoHub embeds and quality choice through JavaScript', () async {
    final module = await _bundled('yani');
    final requests = <String>[];
    final result = await runtimeExecutor().execute(
      module,
      'resolveStream',
      const {
        'sourceId': 'https://animego.me/cdn-iframe/5/Team/1/2',
        'quality': '720',
      },
      (raw) async {
        final request = Map<String, dynamic>.from(raw as Map);
        final url = request['url'] as String;
        requests.add(url);
        final text = url.contains('/playlist?')
            ? jsonEncode({
                'items': [
                  {
                    'season': 1,
                    'episode': 2,
                    'voiceStudio': 'Team',
                    'vkId': 'video-2',
                  },
                ],
              })
            : url.endsWith('/video/video-2')
            ? jsonEncode({
                'sources': {
                  'hlsUrl': 'https://cdn.example/master.m3u8',
                  'mpegHighUrl': 'https://cdn.example/720.mp4',
                },
              })
            : '<video-player data-title-id="title-1" data-publisher-id="pub-1" data-aggregator="aggr-1"></video-player>';
        return {
          'status': 200,
          'url': url,
          'headers': const <String, String>{},
          'text': text,
        };
      },
    );

    expect(result, isA<Map>());
    expect((result as Map)['url'], 'https://cdn.example/720.mp4');
    expect(result['quality'], '720');
    expect(requests, hasLength(3));
  }, skip: skipQuickJs);

  test('Yani keeps the CVH-only episode and selects the requested voice and episode', () async {
    final module = await _bundled('yani');
    const iframe =
        'https://ru.yummyani.me/iframeCVH.html?dubbing_code=Dream+Cast&anime_id=59088&episode=13';
    final urls = <Uri>[];
    Future<Map<String, dynamic>> request(Object? raw) async {
      final uri = Uri.parse((raw as Map)['url'] as String);
      urls.add(uri);
      final data = switch (uri.path) {
        '/anime' => {
          'response': [
            {
              'anime_id': 4712,
              'remote_ids': {'shikimori_id': 50608},
            },
            {
              'anime_id': 13079,
              'remote_ids': {'shikimori_id': 59088},
            },
          ],
        },
        '/anime/13079/videos' => {
          'response': [
            {
              'number': 12,
              'iframe_url': '//kodikplayer.com/season/7',
              'data': {
                'dubbing': 'Озвучка Dream Cast',
                'player': 'Плеер Kodik',
              },
            },
            {
              'number': 13,
              'iframe_url': iframe,
              'data': {'dubbing': 'Озвучка Dream Cast', 'player': 'Плеер CVH'},
            },
          ],
        },
        '/api/v1/player/sv/playlist' => {
          'items': [
            {
              'season': 4,
              'episode': 13,
              'voiceStudio': 'Another',
              'vkId': 'wrong-voice',
            },
            {
              'season': 4,
              'episode': 12,
              'voiceStudio': 'Dream Cast',
              'vkId': 'wrong-episode',
            },
            {
              'season': 4,
              'episode': 13,
              'voiceStudio': 'Dream Cast',
              'vkId': 'correct',
            },
          ],
        },
        '/api/v1/player/sv/video/correct' => {
          'sources': {'mpegHighUrl': 'https://cdn.example/13.mp4'},
        },
        _ => throw StateError('unexpected request: $uri'),
      };
      return {'status': 200, 'url': uri.toString(), 'text': jsonEncode(data)};
    }

    final result = await runtimeExecutor().execute(
      module,
      'findSources',
      const {
        'shikimoriId': 59088,
        'queries': ['Токийские мстители: Битва трёх небожителей'],
      },
      request,
    );
    final episodes = (result as List).single['episodes'] as List;
    expect(episodes.map((e) => e['ordinal']), [12, 13]);
    expect(episodes.map((e) => e['resolverSource']), ['kodik', 'yani']);
    expect(
      urls,
      hasLength(2),
      reason: 'optional frames are off the discovery path',
    );
    final stream = await runtimeExecutor().execute(module, 'resolveStream', {
      'sourceId': episodes.last['resolverId'],
      'quality': '720',
    }, request);
    expect(urls[2].queryParameters['id'], '59088');
    expect((stream as Map)['url'], 'https://cdn.example/13.mp4');
  }, skip: skipQuickJs);

  test('AnimeVost retries a transient playlist failure without changing the season', () async {
    final module = await _bundled('animevost');
    var playlistCalls = 0;
    final result = await runtimeExecutor().execute(
      module,
      'findSources',
      const {
        'shikimoriId': 59088,
        'queries': ['Токийские мстители: Битва трёх небожителей'],
      },
      (raw) async {
        final request = raw as Map;
        if ((request['url'] as String).endsWith('/search')) {
          return {
            'status': 200,
            'text': jsonEncode({
              'data': [
                {'id': 123, 'title': 'Токийские мстители 2 сезон'},
                {
                  'id': 4000,
                  'title': 'Токийские мстители: Битва трех небожителей / Tokyo Revengers: Santen Sensou-hen [1-13 из 13]',
                },
              ],
            }),
          };
        }
        expect(request['body'], 'id=4000');
        if (++playlistCalls == 1) return {'status': 503, 'text': ''};
        return {
          'status': 200,
          'text': '[{"name":"13 серия","hd":"https://cdn.example/13.mp4"}]',
        };
      },
    );
    expect(playlistCalls, 2);
    expect((result as List).single['episodes'].single['ordinal'], 13);
  }, skip: skipQuickJs);

  test('Yani resolves Aniboom and Aksor embed players in JavaScript', () async {
    final module = await _bundled('yani');
    final executor = runtimeExecutor();
    final aniboom = await executor.execute(
      module,
      'resolveStream',
      const {'sourceId': 'https://aniboom.one/embed/42', 'quality': 'auto'},
      (raw) async {
        final request = Map<String, dynamic>.from(raw as Map);
        return {
          'status': 200,
          'url': request['url'],
          'headers': const <String, String>{},
          'text': '<div id="video" data-parameters="{&quot;hls&quot;:{&quot;src&quot;:&quot;https://cdn.example/aniboom.m3u8&quot;}}"></div>',
        };
      },
    );
    expect((aniboom as Map)['url'], 'https://cdn.example/aniboom.m3u8');
    expect(aniboom['kind'], 'hls');

    final aksor = await executor.execute(
      module,
      'resolveStream',
      const {
        'sourceId': 'https://player.aksor.tv/video/12345',
        'quality': '720',
      },
      (raw) async {
        final request = Map<String, dynamic>.from(raw as Map);
        return {
          'status': 200,
          'url': request['url'],
          'headers': const <String, String>{},
          'text': jsonEncode({
            'qualities': {
              'q1080': 'https://cdn.example/1080.mp4',
              'q720': 'https://cdn.example/720.mp4',
            },
          }),
        };
      },
    );
    expect((aksor as Map)['url'], 'https://cdn.example/720.mp4');
    expect(aksor['quality'], '720');
  }, skip: skipQuickJs);

  test(
    'large replies remain data and rejected requests can be handled',
    () async {
      final text = 'кадры 🐾\n\u0000"\\' * 12000;
      final result = await runtimeExecutor().execute(
        _script('''
        async search() {
          const [first, second] = await Promise.all([
            api.request({url: 'https://example.org/missing'}).catch(() => null),
            api.request({url: 'https://example.org/data'})
          ]);
          return [first, second.text];
        }
      '''),
        'search',
        const {},
        (raw) async {
          if ((raw as Map)['url'] == 'https://example.org/missing') {
            throw const FormatException('missing');
          }
          return {'text': text};
        },
      );
      expect(result, [null, text]);
    },
    skip: skipQuickJs,
  );

  test('a failed worker does not poison later operations', () async {
    final executor = runtimeExecutor();
    Future<Map<String, dynamic>> offline(Object? _) async =>
        throw StateError('unexpected HTTP');
    for (final body in [
      'throw new Error("bad response")',
      'const cycle = {}; cycle.self = cycle; return cycle',
      'return "x".repeat(5 * 1024 * 1024)',
    ]) {
      await expectLater(
        executor.execute(
          _script('search() { $body; }'),
          'search',
          const {},
          offline,
        ),
        throwsFormatException,
      );
    }
    await expectLater(
      runtimeExecutor(memoryLimitBytes: 1024 * 1024).execute(
        _script(
          'search() { return new ArrayBuffer(4 * 1024 * 1024).byteLength; }',
        ),
        'search',
        const {},
        offline,
      ),
      throwsFormatException,
    );
    expect(
      await executor.execute(
        _script('search() { return 42; }'),
        'search',
        const {},
        offline,
      ),
      42,
    );
  }, skip: skipQuickJs);

  test(
    'a busy background queue leaves room for playback and drops expired work',
    () async {
      final executor = runtimeExecutor();
      final gate = Completer<Map<String, dynamic>>();
      final started = Completer<void>();
      var requests = 0;
      final module = _script('''
      async search() { return (await api.request({url: 'https://example.org'})).text; },
      resolveStream() { return {url: 'https://example.org/episode.mp4'}; }
    ''');
      Future<Map<String, dynamic>> block(Object? raw) {
        if (++requests == 8) started.complete();
        return gate.future;
      }

      final active = Future.wait([
        for (var i = 0; i < 8; i++)
          executor.execute(module, 'search', const {}, block),
      ]);
      try {
        await started.future.timeout(const Duration(seconds: 3));
        final short = runtimeExecutor(
          executionTimeout: const Duration(milliseconds: 100),
        );
        await expectLater(
          short.execute(module, 'search', const {}, block),
          throwsA(isA<TimeoutException>()),
        );
        final stream = await executor.execute(
          module,
          'resolveStream',
          const {},
          block,
        );
        expect((stream as Map)['url'], 'https://example.org/episode.mp4');
      } finally {
        gate.complete({'text': 'ok'});
        expect(await active, everyElement('ok'));
      }
      expect(requests, 8);
    },
    skip: skipQuickJs,
  );

  test('quickjs deadline stops a module that never settles', () async {
    final module = SourceModule(
      id: 'runtime-timeout',
      displayName: 'runtime',
      version: '1',
      hosts: const ['example.org'],
      script: '''
          module.exports = {
            search() { return new Promise(() => {}); }
          };
        ''',
    );
    final executor = runtimeExecutor(
      executionTimeout: const Duration(milliseconds: 250),
    );

    await expectLater(
      executor.execute(
        module,
        'search',
        const {},
        (_) async => throw StateError('unexpected network request'),
      ),
      throwsA(anyOf(isA<TimeoutException>(), isA<FormatException>())),
    );
  }, skip: skipQuickJs);

  test('quickjs deadline stops synchronous infinite loops', () async {
    final module = SourceModule(
      id: 'runtime-loop',
      displayName: 'runtime',
      version: '1',
      hosts: const ['example.org'],
      script: '''
          module.exports = {
            search() { while (true) {} }
          };
        ''',
    );
    final executor = runtimeExecutor(
      executionTimeout: const Duration(milliseconds: 350),
    );

    await expectLater(
      executor
          .execute(
            module,
            'search',
            const {},
            (_) async => throw StateError('unexpected network request'),
          )
          .timeout(const Duration(seconds: 5)),
      throwsA(anyOf(isA<TimeoutException>(), isA<FormatException>())),
    );
  }, skip: skipQuickJs);
}

SourceModule _script(String functions) => SourceModule(
  id: 'runtime',
  displayName: 'runtime',
  version: '1',
  hosts: const ['example.org'],
  script: 'module.exports = { $functions };',
);

Future<SourceModule> _bundled(String id) async {
  final manifest = jsonDecode(
    await rootBundle.loadString('assets/source_modules/manifest.json'),
  ) as Map;
  final modules = manifest['modules'] as List;
  final raw = modules.cast<Map>().firstWhere((item) => item['id'] == id);
  final json = Map<String, dynamic>.from(raw);
  final asset = 'assets/source_modules/${json['script']}';
  return SourceModule.fromJson({
    ...json,
    'script': await rootBundle.loadString(asset),
  });
}
