import 'package:anishka/data/api/sources/embed/subtitle_parser.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/services/playback/subtitle_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'audio and subtitle languages stay separate in provider translations',
    () {
      final englishDub = TranslationInfo.fromProvider(title: 'English dub');
      expect(englishDub.audioLanguage, MediaLanguage.english);
      expect(englishDub.kind, TranslationKind.dub);
      final subtitles = TranslationInfo.fromProvider(
        title: 'English subtitles',
      );
      expect(subtitles.audioLanguage, MediaLanguage.japanese);
      expect(subtitles.subtitleLanguage, MediaLanguage.english);
      expect(subtitles.kind, TranslationKind.subtitles);
      final original = TranslationInfo.fromProvider(title: 'Оригинал');
      expect(original.audioLanguage, MediaLanguage.japanese);
      expect(original.kind, TranslationKind.original);
      final studioSubtitles = TranslationInfo.fromProvider(
        title: 'Команда А',
        type: 'subtitles',
      );
      expect(studioSubtitles.kind, TranslationKind.subtitles);
      expect(studioSubtitles.audioLanguage, MediaLanguage.japanese);
      expect(studioSubtitles.subtitleLanguage, MediaLanguage.russian);
      final explicit = TranslationInfo.fromProvider(
        title: 'Команда Б',
        type: 'subtitles',
        audioLanguage: 'eng',
        subtitleLanguage: 'ru-RU',
      );
      expect(explicit.audioLanguage, MediaLanguage.english);
      expect(explicit.subtitleLanguage, MediaLanguage.russian);
      final reportedSubtitleLanguage = TranslationInfo.fromProvider(
        title: 'Studio',
        type: 'subtitles',
        language: 'en',
      );
      expect(reportedSubtitleLanguage.audioLanguage, MediaLanguage.japanese);
      expect(reportedSubtitleLanguage.subtitleLanguage, MediaLanguage.english);
    },
  );

  test('translation metadata and subtitle files survive all cache models', () {
    const subtitle = SubtitleSource(
      url: 'https://cdn.example/en.vtt',
      title: 'English',
      language: MediaLanguage.english,
      headers: {'Referer': 'https://source.example/'},
    );
    final source = UnifiedSource(
      id: 'sub',
      providerId: 'test',
      title: 'studio',
      translation: TranslationInfo.fromProvider(title: 'English subtitles'),
      episodes: const [
        UnifiedEpisode(id: '1', ordinal: 1, title: '1', subtitles: [subtitle]),
      ],
    );
    final cached = UnifiedSource.fromJson(source.toJson());
    expect(cached.translation.audioLanguage, MediaLanguage.japanese);
    expect(cached.translation.subtitleLanguage, MediaLanguage.english);
    expect(
      cached.copyWith(title: 'renamed').translation.kind,
      TranslationKind.subtitles,
    );
    expect(cached.episodes.single.subtitles.single.headers, subtitle.headers);
    final episode = AnimeEpisode.fromJson({
      'id': '1',
      'ordinal': 1,
      'subtitles': [subtitle.toJson()],
    });
    expect(
      AnimeEpisode.fromJson(episode.copyWith().toJson())
          .subtitles
          .single
          .language,
      MediaLanguage.english,
    );
    final stream = ResolvedStream(
      url: 'https://cdn.example/main.m3u8',
      subtitles: const [subtitle],
      variants: const {
        '720': ResolvedStream(
          url: 'https://cdn.example/720.m3u8',
          subtitles: [subtitle],
        ),
      },
    );
    final restored = ResolvedStream.fromJson(stream.toJson());
    expect(restored.subtitles.single.url, subtitle.url);
    expect(restored.variants['720']!.subtitles.single.url, subtitle.url);
    expect(
      UnifiedSource.fromJson({'id': 'old', 'title': 'субтитры Команда'})
          .translation
          .kind,
      TranslationKind.subtitles,
    );
  });

  test(
    'subtitle parser accepts real player formats and rejects invalid schemes',
    () {
      final tracks = parseSubtitles(
        '[Русский]//cdn.example/ru.vtt,[English]/en.srt',
        baseUrl: 'https://player.example/embed/1',
      );
      expect(tracks.map((track) => track.language), [
        MediaLanguage.russian,
        MediaLanguage.english,
      ]);
      expect(tracks.last.url, 'https://player.example/en.srt');
      expect(
        parseSubtitles([
          {'src': 'javascript:alert(1)'},
          {'url': '/ja.ass', 'label': 'Original', 'lang': 'jpn'},
        ], baseUrl: 'https://player.example/').single.language,
        MediaLanguage.japanese,
      );
      final html = subtitlesFromHtml('''
      <track kind="subtitles" src="/en.vtt" label="English" srclang="en">
      <script>var subtitles = [{"src":"/ru.vtt","label":"Русский"}];
      subtitle: "[English]/en.vtt",</script>
    ''', baseUrl: 'https://player.example/');
      expect(html, hasLength(2));
      expect(
        html.map((track) => track.url),
        containsAll([
          'https://player.example/en.vtt',
          'https://player.example/ru.vtt',
        ]),
      );
    },
  );

  test('browser subtitles preserve timings and text for SRT and ASS', () {
    final srt = subtitleToWebVtt(
      '\uFEFF1\r\n00:00:01,250 --> 00:00:03,500\r\nhello\r\n',
    );
    expect(srt, startsWith('WEBVTT\n\n'));
    expect(srt, contains('00:00:01.250 --> 00:00:03.500\nhello'));
    final ass = subtitleToWebVtt(r'''
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.25,0:00:03.50,Default,,0,0,0,,{\i1}hello, world\Nnext line
''');
    expect(
      ass,
      contains('00:00:01.250 --> 00:00:03.500\nhello, world\nnext line'),
    );
    expect(
      () => subtitleToWebVtt('<html>unavailable</html>'),
      throwsFormatException,
    );
  });
}
