import 'dart:async';

import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_http.dart';
import 'package:anishka/utils/windows1251.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'a closed operation cannot send requests queued behind another worker',
    () async {
      final limiter = SourceModuleRateLimiter();
      final gate = Completer<void>();
      final first = limiter.schedule(() => gate.future);
      var sends = 0;
      final bridge = SourceModuleHttpClient(
        module: _module(),
        rateLimiter: limiter,
        clientFactory: () => MockClient((_) async {
          sends++;
          return http.Response('', 200);
        }),
      );
      final queued = bridge.request({'url': 'https://example.org/queued'});
      bridge.close();
      gate.complete();
      await first;
      await expectLater(queued, throwsStateError);
      await expectLater(
        bridge.request({'url': 'https://example.org/late'}),
        throwsStateError,
      );
      expect(sends, 0);
    },
  );

  test(
    'http bridge rejects non-https and hosts outside the allowlist',
    () async {
      var sends = 0;
      final mock = MockClient((_) async {
        sends++;
        return http.Response('', 200);
      });
      final bridge = SourceModuleHttpClient(
        module: _module(),
        rateLimiter: SourceModuleRateLimiter(),
        clientFactory: () => mock,
      );

      await expectLater(
        bridge.request({'url': 'http://example.org/data'}),
        throwsFormatException,
      );
      await expectLater(
        bridge.request({'url': 'https://outside.example/data'}),
        throwsFormatException,
      );
      await expectLater(
        bridge.request({'url': 'https://user@example.org/data'}),
        throwsFormatException,
      );
      expect(sends, 0);
      mock.close();
    },
  );

  test(
    'http bridge follows allowed redirects and strips cross-host headers',
    () async {
      final requests = <http.Request>[];
      final mock = MockClient((request) async {
        requests.add(request);
        if (requests.length == 1) {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://cdn.example.org/video'},
            isRedirect: true,
          );
        }
        return http.Response('ready', 200);
      });
      final bridge = SourceModuleHttpClient(
        module: _module(),
        rateLimiter: SourceModuleRateLimiter(),
        clientFactory: () => mock,
      );

      final response = await bridge.request({
        'url': 'https://example.org/start',
        'headers': {'x-api-key': 'secret', 'accept': 'application/json'},
      });

      expect(response['url'], 'https://cdn.example.org/video');
      expect(response['text'], 'ready');
      expect(requests, hasLength(2));
      expect(requests.first.headers['x-api-key'], 'secret');
      expect(requests.last.headers.containsKey('x-api-key'), isFalse);
      expect(requests.last.headers['accept'], 'application/json');
      mock.close();
    },
  );

  test('http bridge blocks a redirect outside the module allowlist', () async {
    var sends = 0;
    final mock = MockClient((_) async {
      sends++;
      return http.Response(
        '',
        302,
        headers: {'location': 'https://attacker.invalid/collect'},
        isRedirect: true,
      );
    });
    final bridge = SourceModuleHttpClient(
      module: _module(),
      rateLimiter: SourceModuleRateLimiter(),
      clientFactory: () => mock,
    );

    await expectLater(
      bridge.request({'url': 'https://example.org/start'}),
      throwsFormatException,
    );
    expect(sends, 1);
    mock.close();
  });

  test(
    'http bridge decodes legacy windows-1251 pages without a charset',
    () async {
      final mock = MockClient((_) async {
        return http.Response.bytes(
          const Windows1251Codec().encode('Магическая битва'),
          200,
        );
      });
      final bridge = SourceModuleHttpClient(
        module: _module(),
        rateLimiter: SourceModuleRateLimiter(),
        clientFactory: () => mock,
      );

      final response = await bridge.request({
        'url': 'https://example.org/search',
      });

      expect(response['text'], 'Магическая битва');
      mock.close();
    },
  );
}

SourceModule _module() => SourceModule(
  id: 'example',
  displayName: 'example',
  version: '1',
  hosts: const ['EXAMPLE.ORG'],
  script: 'module.exports = {};',
);
