import 'dart:convert';
import 'dart:typed_data';

import 'package:anishka/core/api/sources/kodik.dart';
import 'package:anishka/core/api/sources/yani.dart';
import 'package:anishka/core/models/translation.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Yani keeps subtitles, English dubbing and Japanese original', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.yani.tv'))
      ..httpClientAdapter = _Adapter();
    final sources = await Yani(dio: dio).findSources(42, queries: ['test']);
    expect(sources, hasLength(4));
    final subtitled = sources!.singleWhere(
      (source) => source.translation.kind == TranslationKind.subtitles,
    );
    expect(subtitled.title, 'Субтитры Команда А');
    expect(subtitled.translation.audioLanguage, MediaLanguage.japanese);
    expect(subtitled.translation.subtitleLanguage, MediaLanguage.russian);
    expect(subtitled.episodes.single.resolverSource, 'kodik');
    expect(
      sources.any(
        (source) => source.translation.audioLanguage == MediaLanguage.english,
      ),
      isTrue,
    );
    final original = sources.singleWhere(
      (source) => source.translation.kind == TranslationKind.original,
    );
    expect(original.translation.audioLanguage, MediaLanguage.japanese);
    final refreshed = await Yani(dio: dio).getSource(subtitled.id);
    expect(refreshed!.translation.kind, TranslationKind.subtitles);
    expect(refreshed.id, subtitled.id);
  });

  for (final embed in [true, false]) {
    test('Kodik preserves translation type with embed=$embed', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://kodik-api.com'))
        ..httpClientAdapter = _Adapter(embed: embed);
      final sources = await Kodik(dio: dio).findByShikimoriId(42);
      expect(sources, hasLength(3));
      final subtitles = sources.singleWhere(
        (source) => source.title == 'Команда А',
      );
      expect(subtitles.translation.kind, TranslationKind.subtitles);
      expect(subtitles.translation.audioLanguage, MediaLanguage.japanese);
      expect(subtitles.translation.subtitleLanguage, MediaLanguage.russian);
      expect(
        sources
            .singleWhere((source) => source.title == 'English dub')
            .translation
            .audioLanguage,
        MediaLanguage.english,
      );
      expect(
        sources
            .singleWhere((source) => source.title == 'Оригинал')
            .translation
            .kind,
        TranslationKind.original,
      );
    });
  }
}

class _Adapter implements HttpClientAdapter {
  _Adapter({this.embed = true});
  final bool embed;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.host == 'api.yani.tv') {
      if (options.uri.path == '/anime') {
        return _json({
          'response': [
            {
              'anime_id': 1,
              'title': 'test',
              'remote_ids': {'shikimori_id': 42},
            },
          ],
        });
      }
      if (options.uri.path.endsWith('/videos')) {
        return _json({
          'response': [
            for (final title in [
              'Озвучка Команда А',
              'Субтитры Команда А',
              'English dub',
              'Оригинал',
            ])
              {
                'number': '1',
                'iframe_url': 'https://kodikplayer.com/video/1/hash/720p',
                'data': {'player': 'Kodik', 'dubbing': title},
              },
          ],
        });
      }
      return _json({
        'response': {'title': 'test'},
      });
    }
    if (options.uri.host == 'kodik-api.com') {
      return _json({
        'results': [
          for (final (index, title) in [
            'Команда А',
            'English dub',
            'Оригинал',
          ].indexed)
            {
              'id': 'video-${index + 1}',
              'title': 'test',
              'type': 'anime',
              'link': '//kodikplayer.com/video/${index + 1}/hash/720p',
              'translation': {
                'id': index + 1,
                'title': title,
                'type': index == 0 ? 'subtitles' : 'voice',
              },
            },
        ],
      });
    }
    if (options.uri.host == 'kodikplayer.com') {
      return ResponseBody.fromString(
        embed
            ? '''
        <div class="movie-translations-box"><select>
        <option value="1" data-media-id="1" data-media-hash="hash" data-title="Команда А">Команда А</option>
        <option value="2" data-media-id="2" data-media-hash="hash" data-title="English dub">English dub</option>
        <option value="3" data-media-id="3" data-media-hash="hash" data-title="Оригинал">Оригинал</option>
        </select></div>
      '''
            : '',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/html'],
        },
      );
    }
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object value) => ResponseBody.fromString(
  jsonEncode(value),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);
