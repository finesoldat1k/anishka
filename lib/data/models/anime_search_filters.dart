/// Server-side catalog filters shared by search, providers, and cache keys.
class AnimeSearchFilters {
  const AnimeSearchFilters({
    this.kind,
    this.status,
    this.year,
    this.minScore,
    this.genreId,
    this.order = 'popularity',
  });

  final String? kind;
  final String? status;
  final int? year;
  final int? minScore;
  final int? genreId;
  final String order;

  int get activeCount => [
    kind != null,
    status != null,
    year != null,
    minScore != null,
    genreId != null,
    order != 'popularity',
  ].where((active) => active).length;

  bool get isEmpty => activeCount == 0;

  Map<String, String> toQueryParameters() => {
    'order': order,
    'kind': ?kind,
    'status': ?status,
    if (year != null) 'season': '$year',
    if (minScore != null) 'score': '$minScore',
    if (genreId != null) 'genre': '$genreId',
  };

  String get cacheKey => Uri(queryParameters: toQueryParameters()).query;

  @override
  bool operator ==(Object other) =>
      other is AnimeSearchFilters &&
      other.kind == kind &&
      other.status == status &&
      other.year == year &&
      other.minScore == minScore &&
      other.genreId == genreId &&
      other.order == order;

  @override
  int get hashCode => Object.hash(kind, status, year, minScore, genreId, order);
}

class AnimeGenre {
  const AnimeGenre({required this.id, required this.name});

  final int id;
  final String name;
}
