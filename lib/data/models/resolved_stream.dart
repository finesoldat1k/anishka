// A resolved, directly playable stream with the headers it requires.
//
// Provider players (Kodik, Aniboom, CDNVideoHub, ...) hand out signed URLs
// that reject requests without a matching `Referer`/`Origin`. Carrying those
// headers next to the URL lets the player feed them to media_kit instead of
// silently failing with a 403.

import 'package:anishka/data/models/translation.dart';
import 'package:anishka/utils/json_utils.dart';

/// Container/transport kind of a resolved stream.
enum StreamKind {
  /// Unknown or auto-detected by the player.
  auto,

  /// HTTP Live Streaming playlist.
  hls,

  /// MPEG-DASH manifest.
  dash,

  /// Progressive MP4 file.
  mp4;

  static StreamKind fromUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    if (path.endsWith('.m3u8')) return StreamKind.hls;
    if (path.endsWith('.mpd')) return StreamKind.dash;
    if (path.endsWith('.mp4')) return StreamKind.mp4;
    return StreamKind.auto;
  }

  String get wireName => name;

  static StreamKind fromWire(String? value) {
    return switch (value) {
      'hls' => StreamKind.hls,
      'dash' => StreamKind.dash,
      'mp4' => StreamKind.mp4,
      _ => StreamKind.auto,
    };
  }
}

/// A direct stream URL plus everything needed to play it.
class ResolvedStream {
  const ResolvedStream({
    required this.url,
    this.headers = const {},
    this.kind = StreamKind.auto,
    this.quality,
    this.variants = const {},
    this.subtitles = const [],
  });

  /// Absolute, directly playable URL.
  final String url;

  /// HTTP headers the CDN expects (referer, origin, user-agent, ...).
  final Map<String, String> headers;

  /// Stream container.
  final StreamKind kind;

  /// Quality label this URL represents (e.g. `720`), when known.
  final String? quality;

  /// Every quality returned by the resolver in the same response.
  ///
  /// Kodik and HDRezka hand out all available quality buckets at once but
  /// only one URL is needed for playback. Keeping the rest lets the player
  /// show the real quality menu and switch without another network request.
  final Map<String, ResolvedStream> variants;
  final List<SubtitleSource> subtitles;

  bool get isPlayable {
    final uri = Uri.tryParse(url.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// Common CDN expiration parameters are epoch seconds or milliseconds.
  /// Unknown signature formats still use the repository's short cache TTL.
  DateTime? get expiresAt {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    DateTime? earliest;
    for (final key in const ['expires', 'expire', 'expires_at', 'exp', 'e']) {
      final raw = int.tryParse(uri.queryParameters[key] ?? '');
      if (raw == null || raw < 1000000000 || raw > 8640000000000000) continue;
      final value = DateTime.fromMillisecondsSinceEpoch(
        raw < 100000000000 ? raw * 1000 : raw,
      );
      if (earliest == null || value.isBefore(earliest)) earliest = value;
    }
    return earliest;
  }

  bool get isExpired =>
      expiresAt?.isBefore(DateTime.now().add(const Duration(seconds: 10))) ??
      false;

  ResolvedStream copyWith({
    String? url,
    Map<String, String>? headers,
    StreamKind? kind,
    String? quality,
    Map<String, ResolvedStream>? variants,
    List<SubtitleSource>? subtitles,
  }) {
    return ResolvedStream(
      url: url ?? this.url,
      headers: headers ?? this.headers,
      kind: kind ?? this.kind,
      quality: quality ?? this.quality,
      variants: variants ?? this.variants,
      subtitles: subtitles ?? this.subtitles,
    );
  }

  /// Copies this stream and all variant/subtitle collections immutably.
  ResolvedStream immutableSnapshot() => ResolvedStream(
    url: url,
    headers: Map.unmodifiable(headers),
    kind: kind,
    quality: quality,
    variants: Map.unmodifiable(
      variants.map(
        (quality, stream) => MapEntry(quality, stream.immutableSnapshot()),
      ),
    ),
    subtitles: List.unmodifiable(
      subtitles.map((subtitle) => subtitle.immutableSnapshot()),
    ),
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    if (headers.isNotEmpty) 'headers': headers,
    'kind': kind.wireName,
    if (quality != null) 'quality': quality,
    if (subtitles.isNotEmpty)
      'subtitles': subtitles.map((track) => track.toJson()).toList(),
    if (variants.isNotEmpty)
      'variants': variants.map(
        (key, value) =>
            MapEntry(key, value.copyWith(variants: const {}).toJson()),
      ),
  };

  factory ResolvedStream.fromJson(Map<String, dynamic> json) {
    return _decode(json, includeVariants: true);
  }

  static ResolvedStream _decode(
    Map<String, dynamic> json, {
    required bool includeVariants,
  }) {
    final rawVariants = json['variants'];
    return ResolvedStream(
      url: asString(json['url']) ?? '',
      headers: asStringMap(json['headers']),
      kind: StreamKind.fromWire(asString(json['kind'])),
      quality: asString(json['quality']),
      subtitles: SubtitleSource.listFromJson(json['subtitles']),
      variants: includeVariants && rawVariants is Map
          ? {
              for (final entry in rawVariants.entries)
                if (entry.value is Map)
                  entry.key.toString(): _decode(
                    asMap(entry.value),
                    includeVariants: false,
                  ),
            }
          : const {},
    );
  }

  @override
  String toString() =>
      'ResolvedStream(${kind.name}, quality: $quality, headers: ${headers.keys.join(', ')})';
}
