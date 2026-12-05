import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Prefers fresh, small renditions without mixing URLs and playback metadata.
ResolvedStream selectFramePreviewStream(
  AnimeEpisode episode,
  ResolvedStream playback,
) {
  for (final quality in const ['480', '720']) {
    for (final stream in [
      playback.variants[quality],
      if (playback.quality == quality) playback,
    ]) {
      if (stream != null && stream.isPlayable && !stream.isExpired) {
        return stream;
      }
    }
  }

  for (final quality in const ['480', '720']) {
    final url = episode.hlsForQuality(quality);
    if (url == null) continue;
    final stream = ResolvedStream(
      url: url,
      headers: episode.streamHeaders,
      kind: StreamKind.fromUrl(url),
      quality: quality,
    );
    if (stream.isPlayable && !stream.isExpired) return stream;
  }

  return playback;
}
