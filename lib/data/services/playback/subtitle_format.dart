/// Browsers accept WebVTT; native mpv also understands SRT and ASS directly.
String subtitleToWebVtt(String data) {
  final text = data.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n');
  if (text.trimLeft().startsWith('WEBVTT')) return text.trimLeft();
  if (text.contains('[Events]')) return _assToWebVtt(text);
  if (!RegExp(r'\d{2}:\d{2}[,.]\d{3}\s*-->').hasMatch(text)) {
    throw const FormatException('Unsupported subtitle format');
  }
  return 'WEBVTT\n\n${text.replaceAllMapped(RegExp(r'(\d{2}:\d{2}:\d{2}),(\d{3})'), (match) => '${match[1]}.${match[2]}')}';
}

String _assToWebVtt(String data) {
  var events = false;
  var fields = <String>[];
  final cues = <String>[];
  for (final line in data.split('\n')) {
    final value = line.trim();
    if (value.startsWith('[')) {
      events = value.toLowerCase() == '[events]';
      continue;
    }
    if (!events) continue;
    if (value.toLowerCase().startsWith('format:')) {
      fields = value
          .substring(7)
          .split(',')
          .map((field) => field.trim().toLowerCase())
          .toList();
    } else if (value.toLowerCase().startsWith('dialogue:')) {
      final parts = value.substring(9).split(',');
      final start = fields.indexOf('start');
      final end = fields.indexOf('end');
      final text = fields.indexOf('text');
      if (start < 0 ||
          end < 0 ||
          text != fields.length - 1 ||
          parts.length < fields.length) {
        continue;
      }
      String timestamp(String value) {
        final match = RegExp(r'^(\d+):(\d{2}):(\d{2})\.(\d{2})$')
            .firstMatch(value.trim());
        if (match == null) throw const FormatException('Invalid ASS timestamp');
        return '${match[1]!.padLeft(2, '0')}:${match[2]}:${match[3]}.${match[4]}0';
      }

      final caption = parts
          .skip(text)
          .join(',')
          .replaceAll(RegExp(r'\{[^}]*\}'), '')
          .replaceAll(r'\N', '\n')
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\h', ' ')
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
      cues.add(
        '${timestamp(parts[start])} --> ${timestamp(parts[end])}\n$caption',
      );
    }
  }
  if (cues.isEmpty) throw const FormatException('No ASS cues');
  return 'WEBVTT\n\n${cues.join('\n\n')}\n';
}
