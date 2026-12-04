import 'package:anishka/data/models/shikimori_anime.dart';

/// Catalog operations required by home and search screens.
///
/// Keeping this contract small prevents a catalog view model from depending on
/// playback or detail-specific data access.
abstract interface class AnimeCatalogRepository {
  /// Loads one catalog page, applying ordering and optional status/kind filters.
  /// Non-positive pages or limits return no items; [refresh] bypasses cached data.
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  });

  /// Searches catalog titles; a blank query returns no items without a request.
  /// [refresh] requests current provider data instead of a cached search.
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
  });
}
