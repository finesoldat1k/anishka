// Explicit live diagnostic, excluded from the ordinary offline test suite.
// flutter test tool/api_probe_test.dart --reporter expanded
// Set ANISHKA_PROBE_FRAMES=1 to also decode a frame from each resolved stream.
import 'dart:convert';
import 'dart:io';

import 'package:anishka/data/mappers/anime_model_mapper.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/repositories/loaders/anime_source_loader.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/services/playback/frame_extractor_native.dart';
import 'package:anishka/data/services/source_modules/source_module.dart';
import 'package:anishka/data/services/source_modules/source_module_executor.dart';
import 'package:anishka/data/services/source_modules/source_module_executor_native.dart';
import 'package:anishka/data/storage/app_data_files_native.dart';
import 'package:anishka/data/storage/app_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('live source and frame availability report', () async {
    // This explicit diagnostic opts out of flutter_test's fake HTTP client.
    HttpOverrides.global = null;
    // This diagnostic uses an isolated in-memory preferences backend.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tmp = await Directory.systemTemp.createTemp('anishka-probe-');
    addTearDown(() => tmp.delete(recursive: true));
    final storage = await AppStorage.open(
      prefs,
      files: NativeAppDataFiles(tmp.path),
    );
    addTearDown(storage.themes.dispose);
    addTearDown(storage.sourceModules.dispose);
    addTearDown(storage.config.dispose);
    final probe = _Probe();
    expect(
      File(probe.engine.workerPath!).existsSync(),
      isTrue,
      reason: 'build the Linux release first',
    );
    final services = AppServices(
      prefs: prefs,
      sourceModules: storage.sourceModules,
      sourceExecutor: probe,
    );
    addTearDown(services.dispose);
    expect(services.allSources, isNotEmpty);
    final id = int.parse(Platform.environment['ANISHKA_PROBE_ID'] ?? '40748');
    final metadata = await services.repository.getBaseDetails(id);
    expect(metadata, isNotNull);
    final discoveryOnly =
        Platform.environment['ANISHKA_PROBE_DISCOVERY_ONLY'] == '1';
    final results = await Future.wait(
      services.allSources.map((provider) async {
        final elapsed = Stopwatch()..start();
        final report = <String, Object?>{
          'provider': provider.id,
          'requests': probe.events[provider.id] = <String>[],
        };
        ResolvedStream? stream;
        try {
          final sources = await const AnimeSourceLoader().load(
            shikimoriId: id,
            providers: [provider],
            metadata: metadata,
          );
          report['discoveryMs'] = elapsed.elapsedMilliseconds;
          report['sources'] = sources.length;
          report['episodes'] = sources
              .map((s) => s.episodes.length)
              .toSet()
              .toList();
          report['resolvers'] = sources
              .expand((s) => s.episodes)
              .map((e) => e.resolverSource ?? 'direct')
              .toSet()
              .toList();
          final playable = sources
              .expand((source) => source.episodes)
              .where(
                (episode) =>
                    episode.hasDirectStream ||
                    episode.canResolve ||
                    episode.embedUrl != null,
              )
              .firstOrNull;
          if (!discoveryOnly && playable != null) {
            final episode = const AnimeModelMapper().toEpisode(playable);
            stream = await services.resolveStreamDetailed(
              episode,
              quality: '480',
            );
            report['stream'] = stream?.kind.name ?? 'unavailable';
            report['requiredHeaders'] = stream?.headers.keys.toList();
            if (stream != null) report.addAll(await _inspectStream(stream));
          }
        } catch (error) {
          // Do not log signed URLs, tokens or provider payloads.
          report['failedAfterMs'] = elapsed.elapsedMilliseconds;
          report['errorType'] = error.runtimeType.toString();
        }
        return (report: report, stream: stream);
      }),
    );

    if (Platform.environment['ANISHKA_PROBE_FRAMES'] == '1') {
      MediaKit.ensureInitialized();
      for (final result in results) {
        final stream = result.stream;
        if (stream == null) continue;
        final extractor = NativeFrameExtractor(
          stream,
          onError: (error) {
            result.report['frameErrorType'] = error.runtimeType.toString();
            if (error is StateError) {
              final redacted = error.message.toString().replaceAll(
                RegExp(r'https?://[^\s]+'),
                '[url]',
              );
              result.report['frameError'] = redacted.length > 300
                  ? redacted.substring(0, 300)
                  : redacted;
            }
          },
        );
        try {
          final jpeg = await extractor.extract(const Duration(seconds: 30));
          result.report['frameAt30s'] = jpeg != null && jpeg.isNotEmpty;
        } finally {
          await extractor.dispose();
        }
      }
    }
    // Availability varies by IP, credentials and upstream state. This is a
    // report rather than an assertion that every third-party service is up.
    // ignore: avoid_print
    print(
      const JsonEncoder.withIndent('  ')
          .convert(results.map((r) => r.report).toList()),
    );
  }, timeout: const Timeout(Duration(minutes: 3)));
}

class _Probe implements SourceModuleExecutor {
  final events = <String, List<String>>{};
  final engine = FlutterJsSourceModuleExecutor(
    workerPath: File('build/linux/x64/release/bundle/lib/anishka_source_worker')
        .absolute
        .path,
  );

  @override
  Future<Object?> execute(
    SourceModule module,
    String operation,
    Map<String, dynamic> payload,
    SourceModuleHttpRequest request,
  ) async {
    final log = events[module.id]!;
    try {
      final result = await engine.execute(module, operation, payload, (
        raw,
      ) async {
        final host = Uri.tryParse((raw as Map)['url'].toString())?.host;
        final elapsed = Stopwatch()..start();
        try {
          final response = await request(raw);
          log.add(
            '$host ${response['status']} ${(response['text'] as String).length} ${elapsed.elapsedMilliseconds}ms',
          );
          return response;
        } catch (error) {
          log.add(
            '$host ${error.runtimeType} ${elapsed.elapsedMilliseconds}ms',
          );
          rethrow;
        }
      });
      if (result is List) log.add('$operation: ${result.length}');
      return result;
    } catch (error) {
      log.add('$operation: ${error.runtimeType}');
      rethrow;
    }
  }
}

Future<Map<String, Object?>> _inspectStream(ResolvedStream stream) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client
        .getUrl(Uri.parse(stream.url))
        .timeout(const Duration(seconds: 6));
    stream.headers.forEach(request.headers.set);
    request.headers.set('Range', 'bytes=0-1023');
    final response = await request.close().timeout(const Duration(seconds: 6));
    final chunk = await response.first.timeout(const Duration(seconds: 6));
    return {
      'httpStatus': response.statusCode,
      'contentType': response.headers.contentType?.mimeType,
      if (stream.kind == StreamKind.hls)
        'playlistReceived': utf8
            .decode(chunk, allowMalformed: true)
            .trimLeft()
            .startsWith('#EXTM3U'),
    };
  } catch (error) {
    return {'streamRequestError': error.runtimeType.toString()};
  } finally {
    client.close(force: true);
  }
}
