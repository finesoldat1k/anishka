import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Playback data contract kept separate from catalog and metadata loading.
abstract interface class AnimePlaybackRepository {
  Future<AnimeRelease> release(int id, {bool refresh = false});

  Future<AnimeSource?> refreshPlaybackSource(AnimeSource source);

  Future<AnimeEpisode> refreshPlaybackEpisode(
    AnimeEpisode episode, {
    AnimeSource? source,
    required int releaseId,
  });

  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  });
}
