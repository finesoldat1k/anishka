import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/resolved_stream.dart';
import 'package:anishka/data/models/shikimori_anime.dart';

/// Application data consumed by view models, independent of provider adapters.
abstract interface class AnimeRepository {
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  });

  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
  });

  Future<ShikimoriAnimeDetails> getShikimoriDetails(
    int id, {
    bool refresh = false,
    String? titleHint,
  });

  AnimeWithSources? cachedAnimeWithSources(int shikimoriId);

  Future<AnimeWithSources> getAnimeWithSources(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  });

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
