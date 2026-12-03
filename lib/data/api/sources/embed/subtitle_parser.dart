import 'dart:convert';

import 'package:anishka/data/models/translation.dart';
import 'package:html/parser.dart' as html_parser;

/// Subtitle metadata used by provider players: JSON tracks or [language]URL.
List<SubtitleSource> parseSubtitles(
  Object? value, {
  required String baseUrl,
  Map<String, String> headers = const {},
}) {
  final result = <String, SubtitleSource>{};
  void add(String? raw, String title, Object? language) {
    if (raw == null || raw.trim().isEmpty) return;
    final relative = Uri.tryParse(raw.trim());
    final uri = relative == null
        ? null
        : Uri.tryParse(baseUrl)?.resolveUri(relative);
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      return;
    }
    result.putIfAbsent(
      uri.toString(),
      () => SubtitleSource(
        url: uri.toString(),
        title: title.isEmpty ? 'субтитры' : title,
        language: MediaLanguage.parse(language ?? title),
        headers: headers,
      ),
    );
  }

  void parse(Object? item, [String label = 'субтитры']) {
    if (item is List) {
      for (final entry in item) {
        parse(entry);
      }
    } else if (item is Map) {
      final url = item['url'] ?? item['src'] ?? item['file'];
      if (url is String) {
        add(
          url,
          '${item['label'] ?? item['title'] ?? item['name'] ?? label}',
          item['language'] ?? item['lang'] ?? item['srclang'],
        );
      } else {
        for (final entry in item.entries) {
          parse(entry.value, entry.key.toString());
        }
      }
    } else if (item is String) {
      final text = item.trim();
      if (text.startsWith('{') ||
          text.startsWith('[') ||
          text.startsWith('"')) {
        try {
          parse(jsonDecode(text));
          return;
        } catch (_) {
          // PlayerJS also uses [language]URL instead of JSON.
        }
      }
      if (text.startsWith("'") && text.endsWith("'")) {
        parse(text.substring(1, text.length - 1), label);
        return;
      }
      final matches = RegExp(r'\[([^\]]+)\]([^\[]+)').allMatches(text);
      if (matches.isNotEmpty) {
        for (final match in matches) {
          add(
            match.group(2)!.replaceFirst(RegExp(r',\s*$'), ''),
            match.group(1)!,
            null,
          );
        }
      } else {
        add(text, label, null);
      }
    }
  }

  parse(value);
  return result.values.toList();
}

List<SubtitleSource> subtitlesFromHtml(
  String html, {
  required String baseUrl,
  Map<String, String> headers = const {},
}) {
  final result = <SubtitleSource>[];
  for (final track in html_parser.parse(html).querySelectorAll('track[src]')) {
    if (!const ['subtitles', 'captions'].contains(track.attributes['kind'])) {
      continue;
    }
    result.addAll(
      parseSubtitles(
        {
          'src': track.attributes['src'],
          'label': track.attributes['label'],
          'srclang': track.attributes['srclang'],
        },
        baseUrl: baseUrl,
        headers: headers,
      ),
    );
  }
  for (final match in RegExp(
    r'''(?:var\s+)?subtitles?\s*[:=]\s*(\[[^;\n]*\]|\{[^;\n]*\}|"[^"\n]*"|'[^'\n]*')\s*[;,]''',
    caseSensitive: false,
  ).allMatches(html)) {
    result.addAll(
      parseSubtitles(match.group(1), baseUrl: baseUrl, headers: headers),
    );
  }
  return {for (final track in result) track.url: track}.values.toList();
}
