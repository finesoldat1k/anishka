import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';

/// Playback data contract kept separate from catalog and metadata loading.
abstract interface class AnimePlaybackRepository {
  /// Loads an AniLibria release by provider ID for routes without a chosen source.
  /// Throws if the release cannot be loaded or has no episodes.
  Future<AnimeRelease> release(int id, {bool refresh = false});

  /// Refreshes the selected provider's episodes while retaining catalog metadata.
  /// A missing provider or release with no episodes produces null.
  Future<AnimeSource?> refreshPlaybackSource(AnimeSource source);

  /// Refreshes direct links or invalidates cached lazy resolution before a retry.
  /// A failed refresh leaves the known episode available for another attempt.
  Future<AnimeEpisode> refreshPlaybackEpisode(
    AnimeEpisode episode, {
    AnimeSource? source,
    required int releaseId,
  });

  /// Resolves a playable stream with its required headers and quality variants.
  /// Invalid, expired, unavailable, or unsupported streams produce null.
  Future<ResolvedStream?> resolveStreamDetailed(
    AnimeEpisode episode, {
    String quality = 'auto',
  });
}
