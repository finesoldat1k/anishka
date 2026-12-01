// Explicit live diagnostic, excluded from the ordinary offline test suite.
// flutter test tool/api_probe_test.dart --reporter expanded
// Set ANISHKA_PROBE_FRAMES=1 to also decode a frame from each resolved stream.
import 'dart:convert';
import 'dart:io';

import 'package:anishka/core/api/sources/anilibria.dart';
import 'package:anishka/core/api/sources/resolved_stream.dart';
import 'package:anishka/core/api/sources/source_provider.dart';
import 'package:anishka/core/api/sources/unified_source.dart';
import 'package:anishka/core/api/sources/yani.dart';
import 'package:anishka/core/models/anime_episode.dart';
import 'package:anishka/core/services/app_services.dart';
import 'package:anishka/features/player/frame_extractor_native.dart';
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
    final services = AppServices(prefs: await SharedPreferences.getInstance());
    addTearDown(services.dispose);
    final results = await Future.wait(
      services.allSources.map((provider) async {
        final report = <String, Object?>{'provider': provider.id};
        ResolvedStream? stream;
        try {
          final sources = await _find(provider)
              .timeout(const Duration(seconds: 25));
          report['sources'] = sources.length;
          final playable = sources
              .expand((source) => source.episodes)
              .where(
                (episode) =>
                    episode.hasDirectStream ||
                    episode.canResolve ||
                    episode.embedUrl != null,
              )
              .firstOrNull;
          if (playable != null) {
            report['episodeFields'] = playable.toJson().keys.toList();
            final episode = AnimeEpisode.fromJson({
              'id': playable.id,
              'ordinal': playable.ordinal,
              'name': playable.title,
              'hls_480': playable.hls480,
              'hls_720': playable.hls720,
              'hls_1080': playable.hls1080,
              'resolver_source': playable.resolverSource,
              'resolver_id': playable.resolverId,
              'embed_url': playable.embedUrl,
               'stream_headers': playable.streamHeaders,
               'subtitles': [
                 for (final track in playable.subtitles) track.toJson(),
               ],
             });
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

Future<List<UnifiedSource>> _find(SourceProvider provider) async {
  if (provider is AniLibria) {
    final source = await provider.getSource('anilibria:8789');
    return source == null ? [] : [source];
  }
  if (provider is Yani) {
    return await provider.findSources(
          40748,
          queries: ['Магическая битва', 'Jujutsu Kaisen'],
        ) ??
        [];
  }
  final sources = await provider.findByShikimoriId(
    40748,
    nameHint: 'Магическая битва',
  );
  return [
    for (final source in sources)
      if (source.episodes.isNotEmpty)
        source
      else
        await provider.getSource(source.id) ?? source,
  ];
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
