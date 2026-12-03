import 'package:anishka/data/api/metadata/unified_metadata.dart';

/// Combines metadata using the base identity and the first available field.
class AnimeMetadataMerger {
  const AnimeMetadataMerger();

  UnifiedMetadata merge({
    required int shikimoriId,
    required UnifiedMetadata base,
    required List<UnifiedMetadata> enrichments,
    List<String> screenshots = const [],
  }) {
    String? posterUrl = base.posterUrl;
    String? backgroundUrl = base.backgroundUrl;
    double? score = base.score;
    int? year = base.year;
    int? episodes = base.episodes;
    int? duration = base.duration;
    String? description = base.description;
    String? englishTitle = base.englishTitle;
    String? japaneseTitle = base.japaneseTitle;
    String? status = base.status;
    String? kind = base.kind;
    String? ageRating = base.ageRating;
    List<String> genres = base.genres;
    List<String> studios = base.studios;
    final allScreenshots = <String>{...base.screenshots, ...screenshots};

    for (final metadata in enrichments) {
      posterUrl ??= metadata.posterUrl;
      backgroundUrl ??= metadata.backgroundUrl;
      score ??= metadata.score;
      year ??= metadata.year;
      episodes ??= metadata.episodes;
      duration ??= metadata.duration;
      description ??= metadata.description;
      englishTitle ??= metadata.englishTitle;
      japaneseTitle ??= metadata.japaneseTitle;
      status ??= metadata.status;
      kind ??= metadata.kind;
      ageRating ??= metadata.ageRating;
      if (genres.isEmpty && metadata.genres.isNotEmpty) {
        genres = metadata.genres;
      }
      if (studios.isEmpty && metadata.studios.isNotEmpty) {
        studios = metadata.studios;
      }
      allScreenshots.addAll(metadata.screenshots);
    }

    return base.copyWith(
      shikimoriId: shikimoriId,
      posterUrl: posterUrl,
      backgroundUrl: backgroundUrl,
      score: score,
      year: year,
      episodes: episodes,
      duration: duration,
      description: description,
      englishTitle: englishTitle,
      japaneseTitle: japaneseTitle,
      status: status,
      kind: kind,
      ageRating: ageRating,
      genres: List.unmodifiable(genres),
      studios: List.unmodifiable(studios),
      screenshots: List.unmodifiable(allScreenshots),
    );
  }
}
