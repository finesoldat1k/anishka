import 'package:anishka/utils/json_utils.dart';

enum MediaLanguage {
  unknown('', 'язык не указан'),
  russian('ru', 'русский'),
  english('en', 'английский'),
  japanese('ja', 'японский');

  const MediaLanguage(this.code, this.label);
  final String code;
  final String label;

  static MediaLanguage parse(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    final code = text.split(RegExp('[-_]')).first;
    if (const ['ru', 'rus', 'russian'].contains(code) || text.contains('рус')) {
      return russian;
    }
    if (const ['en', 'eng', 'english'].contains(code) ||
        text.contains('англ') ||
        RegExp(r'\benglish\b').hasMatch(text)) {
      return english;
    }
    if (const ['ja', 'jp', 'jpn', 'japanese'].contains(code) ||
        text.contains('япон') ||
        RegExp(r'\bjapanese\b').hasMatch(text)) {
      return japanese;
    }
    return unknown;
  }
}

enum TranslationKind {
  dub('озвучка'),
  original('оригинал'),
  subtitles('субтитры');

  const TranslationKind(this.label);
  final String label;
}

/// Audio and subtitle languages describe different things, even when a
/// provider presents both as a single "translation".
class TranslationInfo {
  const TranslationInfo({
    this.audioLanguage = MediaLanguage.russian,
    this.kind = TranslationKind.dub,
    this.subtitleLanguage = MediaLanguage.unknown,
  });

  final MediaLanguage audioLanguage;
  final TranslationKind kind;
  final MediaLanguage subtitleLanguage;

  String get label => [
    'аудио: ${audioLanguage.label}',
    kind == TranslationKind.subtitles
        ? 'субтитры: ${subtitleLanguage.label}'
        : kind.label,
  ].join(' · ');

  String get identity =>
      '${audioLanguage.code}:${kind.name}:${subtitleLanguage.code}';

  factory TranslationInfo.fromProvider({
    required String title,
    Object? type,
    Object? audioLanguage,
    Object? subtitleLanguage,
    Object? language,
  }) {
    final text = title.toLowerCase();
    final rawType = type?.toString().toLowerCase() ?? '';
    final subtitles =
        rawType == 'subtitles' ||
        rawType == 'sub' ||
        text.contains('субтитр') ||
        RegExp(r'\b(?:subtitles?|subs?|subbed)\b').hasMatch(text);
    final original =
        rawType == 'original' ||
        text.contains('оригинал') ||
        RegExp(r'\b(?:original|raw)\b').hasMatch(text);
    final namedLanguage = MediaLanguage.parse(title);
    final providerLanguage = MediaLanguage.parse(language);
    final explicitAudio = MediaLanguage.parse(
      audioLanguage ?? (subtitles ? null : providerLanguage.code),
    );
    final explicitSubtitles = MediaLanguage.parse(
      subtitleLanguage ?? (subtitles ? providerLanguage.code : null),
    );
    return TranslationInfo(
      audioLanguage: explicitAudio != MediaLanguage.unknown
          ? explicitAudio
          : subtitles || original
          ? MediaLanguage.japanese
          : namedLanguage != MediaLanguage.unknown
          ? namedLanguage
          : MediaLanguage.russian,
      kind: subtitles
          ? TranslationKind.subtitles
          : original || namedLanguage == MediaLanguage.japanese
          ? TranslationKind.original
          : TranslationKind.dub,
      subtitleLanguage: !subtitles
          ? MediaLanguage.unknown
          : explicitSubtitles != MediaLanguage.unknown
          ? explicitSubtitles
          : namedLanguage != MediaLanguage.unknown &&
                namedLanguage != MediaLanguage.japanese
          ? namedLanguage
          : MediaLanguage.russian,
    );
  }

  Map<String, dynamic> toJson() => {
    'audioLanguage': audioLanguage.code,
    'kind': kind.name,
    'subtitleLanguage': subtitleLanguage.code,
  };

  factory TranslationInfo.fromJson(Map<String, dynamic> json) =>
      TranslationInfo(
        audioLanguage: MediaLanguage.parse(json['audioLanguage']),
        kind: TranslationKind.values.firstWhere(
          (kind) => kind.name == json['kind'],
          orElse: () => TranslationKind.dub,
        ),
        subtitleLanguage: MediaLanguage.parse(json['subtitleLanguage']),
      );
}

/// An external subtitle file supplied by the selected video source.
class SubtitleSource {
  const SubtitleSource({
    required this.url,
    required this.title,
    this.language = MediaLanguage.unknown,
    this.headers = const {},
  });

  final String url;
  final String title;
  final MediaLanguage language;
  final Map<String, String> headers;

  /// Copies this subtitle and its headers into an immutable snapshot.
  SubtitleSource immutableSnapshot() => SubtitleSource(
    url: url,
    title: title,
    language: language,
    headers: Map.unmodifiable(headers),
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'language': language.code,
    if (headers.isNotEmpty) 'headers': headers,
  };

  factory SubtitleSource.fromJson(Map<String, dynamic> json) => SubtitleSource(
    url: asString(json['url']) ?? '',
    title: asString(json['title']) ?? 'субтитры',
    language: MediaLanguage.parse(json['language']),
    headers: asStringMap(json['headers']),
  );

  static List<SubtitleSource> listFromJson(Object? value) =>
      asMapList(value).map(SubtitleSource.fromJson).where((track) {
        final uri = Uri.tryParse(track.url);
        return uri != null &&
            const ['http', 'https'].contains(uri.scheme) &&
            uri.host.isNotEmpty;
      }).toList();
}
