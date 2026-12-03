/// Optional artwork keyed by canonical Shikimori/MyAnimeList IDs.
abstract interface class PosterProvider {
  Future<Map<int, String>> postersForIds(Iterable<int> ids);
}
