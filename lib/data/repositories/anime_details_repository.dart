import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';

/// Detail and related-release operations used by detail screens.
abstract interface class AnimeDetailsRepository {
  /// Loads base metadata for a canonical catalog ID, throwing if it is unknown.
  /// [titleHint] allows fallback providers to identify a title by name.
  Future<ShikimoriAnimeDetails> getShikimoriDetails(
    int id, {
    bool refresh = false,
    String? titleHint,
  });

  /// Returns the last complete result while fresh, without starting a request.
  AnimeWithSources? cachedAnimeWithSources(int shikimoriId);

  /// Loads enriched metadata, translations, episodes, and related catalog items.
  /// Concurrent callers share a load; [onPartial] can receive base metadata for
  /// each caller before the complete result is ready.
  /// [refresh] bypasses cached data; failure to identify the title is an error.
  /// A source failure with no usable episodes is reported for retry and preserves
  /// any complete page already cached before a failed refresh.
  Future<AnimeWithSources> getAnimeWithSources(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  });
}
