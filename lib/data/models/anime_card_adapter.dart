import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/utils/json_utils.dart';

/// Immutable card data normalized from a release, catalog item, or details page.
///
/// Source-specific fields are read once during construction. Create a new
/// adapter when source data or image settings change.
class AnimeCardAdapter {
  /// Maps a supported anime model, rejecting other types with [ArgumentError].
  factory AnimeCardAdapter(Object item) => switch (item) {
    AnimeRelease release => AnimeCardAdapter._(
      id: release.id,
      displayTitle: release.displayTitle,
      posterUrl: release.posterUrl,
      score: release.score,
      year: release.year,
      episodeCount: release.episodeCount,
      ageRating: release.ageRating,
      statusLabel: release.statusLabel,
      isOngoing: release.isOngoing,
      libraryId: release.libraryId,
    ),
    ShikimoriAnime anime => AnimeCardAdapter._(
      id: anime.id,
      displayTitle: anime.displayTitle,
      posterUrl: anime.posterUrl,
      score: asDouble(anime.score),
      year: anime.year,
      episodeCount: _catalogEpisodeCount(anime.episodes, anime.episodesAired),
      statusLabel: anime.statusLabel,
      relationLabel: anime.relationLabel,
      isOngoing: anime.status == 'ongoing',
      libraryId: anime.id,
    ),
    ShikimoriAnimeDetails anime => AnimeCardAdapter._(
      id: anime.id,
      displayTitle: anime.displayTitle,
      posterUrl: anime.posterUrl,
      score: asDouble(anime.score),
      year: anime.year,
      episodeCount: _catalogEpisodeCount(anime.episodes, anime.episodesAired),
      ageRating: anime.rating,
      statusLabel: anime.statusLabel,
      isOngoing: anime.status == 'ongoing',
      libraryId: anime.id,
    ),
    _ => throw ArgumentError('Unsupported type: ${item.runtimeType}'),
  };

  const AnimeCardAdapter._({
    required this.id,
    required this.displayTitle,
    required this.posterUrl,
    required this.score,
    required this.year,
    required this.episodeCount,
    required this.statusLabel,
    required this.isOngoing,
    required this.libraryId,
    this.ageRating,
    this.relationLabel,
  });

  final int id;
  final String displayTitle;
  final String? posterUrl;
  final double? score;
  final int? year;
  final int? episodeCount;
  final String? ageRating;
  final String? relationLabel;
  final String statusLabel;
  final bool isOngoing;

  /// Canonical library key, which can differ from a provider's release ID.
  final int? libraryId;
}

/// Prefers the announced episode total, then aired episodes, then unknown.
int? _catalogEpisodeCount(int total, int aired) =>
    total > 0 ? total : (aired > 0 ? aired : null);
