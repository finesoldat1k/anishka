import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final library = Platform.environment['LIBQUICKJSC_TEST_PATH'];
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
      final executor = const FlutterJsSourceModuleExecutor(
        executionTimeout: Duration(seconds: 3),
      );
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
    skip: library == null ? 'requires the built quickjs test library' : false,
  );

  test(
    'bundled JS providers load and return empty searches through the bridge',
    () async {
      final manifest = jsonDecode(
        await rootBundle.loadString('assets/source_modules/index.json'),
      ) as Map;
      final values = manifest['modules'] as List;
      final executor = const FlutterJsSourceModuleExecutor(
        executionTimeout: Duration(seconds: 5),
      );
      for (final item in values) {
        final moduleJson = Map<String, dynamic>.from(item as Map);
        final asset = moduleJson.remove('scriptAsset') as String;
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
    skip: library == null ? 'requires the built quickjs test library' : false,
  );

  test(
    'all bundled providers can start concurrently as on the details page',
    () async {
      final manifest = jsonDecode(
        await rootBundle.loadString('assets/source_modules/index.json'),
      ) as Map;
      final values = manifest['modules'] as List;
      final executor = const FlutterJsSourceModuleExecutor(
        executionTimeout: Duration(seconds: 5),
      );
      final results = await Future.wait(
        values.map((value) async {
          final item = Map<String, dynamic>.from(value as Map);
          final asset = item.remove('scriptAsset') as String;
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
    skip: library == null ? 'requires the built quickjs test library' : false,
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
    final result =
        await const FlutterJsSourceModuleExecutor(
          executionTimeout: Duration(seconds: 5),
        ).execute(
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);

  test('Sibnet embeds are extracted in the Sibnet JavaScript module', () async {
    final module = await _bundled('sibnet');
    final result =
        await const FlutterJsSourceModuleExecutor(
          executionTimeout: Duration(seconds: 5),
        ).execute(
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);

  test(
    'HDRezka streams are extracted in the HDRezka JavaScript module',
    () async {
      final module = await _bundled('hdrezka');
      final result =
          await const FlutterJsSourceModuleExecutor(
            executionTimeout: Duration(seconds: 5),
          ).execute(
            module,
            'resolveStream',
            const {
              'sourceId': 'hdrezka|https%3A%2F%2Fhdrezka-home.tv%2Fwatch%2F1|7|3|99|1|2|0',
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
    skip: library == null ? 'requires the built quickjs test library' : false,
  );

  test('Yani routes CDNVideoHub embeds and quality choice through JavaScript', () async {
    final module = await _bundled('yani');
    final requests = <String>[];
    final result =
        await const FlutterJsSourceModuleExecutor(
          executionTimeout: Duration(seconds: 5),
        ).execute(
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);

  test('Yani resolves Aniboom and Aksor embed players in JavaScript', () async {
    final module = await _bundled('yani');
    final executor = const FlutterJsSourceModuleExecutor(
      executionTimeout: Duration(seconds: 5),
    );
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);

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
    final executor = const FlutterJsSourceModuleExecutor(
      executionTimeout: Duration(milliseconds: 250),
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);

  test('quickjs interrupt deadline stops synchronous infinite loops', () async {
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
    final executor = const FlutterJsSourceModuleExecutor(
      executionTimeout: Duration(seconds: 2),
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
  }, skip: library == null ? 'requires the built quickjs test library' : false);
}

Future<SourceModule> _bundled(String id) async {
  final manifest = jsonDecode(
    await rootBundle.loadString('assets/source_modules/index.json'),
  ) as Map;
  final modules = manifest['modules'] as List;
  final raw = modules.cast<Map>().firstWhere((item) => item['id'] == id);
  final json = Map<String, dynamic>.from(raw);
  final asset = json.remove('scriptAsset') as String;
  return SourceModule.fromJson({
    ...json,
    'script': await rootBundle.loadString(asset),
  });
}
