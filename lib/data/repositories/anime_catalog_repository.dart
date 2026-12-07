import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/shikimori_anime.dart';

/// Catalog operations required by home and search screens.
///
/// Keeping this contract small prevents a catalog view model from depending on
/// playback or detail-specific data access.
abstract interface class AnimeCatalogRepository {
  /// Loads one catalog page, applying ordering, a title query and status/kind filters.
  /// Non-positive pages or limits return no items; [refresh] bypasses cached data.
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
    String query = '',
  });

  /// Searches titles and filters; a blank query with no filters makes no request.
  /// [refresh] requests current provider data instead of a cached search.
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
    AnimeSearchFilters filters = const AnimeSearchFilters(),
  });

  Future<List<AnimeGenre>> getSearchGenres();
}
