import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';

/// Converts provider-facing records to the models consumed by the app.
///
/// This mapper is stateless: merging providers, caching and request policy stay
/// in repositories, while the shape conversion can be tested independently.
class AnimeModelMapper {
  const AnimeModelMapper({this.sourceName});

  final String? Function(String id)? sourceName;

  ShikimoriAnimeDetails toDetails(UnifiedMetadata metadata) =>
      ShikimoriAnimeDetails(
        id: metadata.shikimoriId > 0 ? metadata.shikimoriId : metadata.id,
        name: metadata.englishTitle ?? metadata.title,
        russian: metadata.title,
        kind: metadata.kind ?? 'tv',
        score: (metadata.score ?? 0).toString(),
        status: metadata.status ?? 'released',
        episodes: metadata.episodes ?? 0,
        episodesAired: metadata.episodes ?? 0,
        image: ShikimoriImage(
          original: metadata.posterUrl,
          preview: metadata.posterUrl,
          x96: null,
          x48: null,
        ),
        url: '',
        airedOn: null,
        releasedOn: null,
        duration: metadata.duration,
        description: metadata.description ?? '',
        descriptionHtml: metadata.description,
        rating: metadata.ageRating,
        english: metadata.englishTitle == null
            ? null
            : List.unmodifiable([metadata.englishTitle!]),
        japanese: metadata.japaneseTitle == null
            ? null
            : List.unmodifiable([metadata.japaneseTitle!]),
        synonyms: null,
        genres: List.unmodifiable(
          metadata.genres.map(
            (genre) =>
                ShikimoriGenre(id: genre.hashCode, name: genre, russian: genre),
          ),
        ),
        studios: List.unmodifiable(
          metadata.studios.map(
            (studio) => ShikimoriStudio(id: studio.hashCode, name: studio),
          ),
        ),
        videos: const [],
        trailerUrl: metadata.trailerUrl,
        trailerThumbnail: metadata.trailerThumbnail,
        trailerSite: metadata.trailerSite,
        screenshots: List.unmodifiable(metadata.screenshots),
        franchise: metadata.franchise,
        metadataPoster: metadata.posterUrl,
        metadataBackground: metadata.backgroundUrl,
        metadataScore: metadata.score,
        metadataYear: metadata.year,
        metadataEpisodes: metadata.episodes,
        metadataDuration: metadata.duration,
        metadataDescription: metadata.description,
        metadataEnglishTitle: metadata.englishTitle,
        metadataGenres: List.unmodifiable(metadata.genres),
        metadataStudios: List.unmodifiable(metadata.studios),
        anilibriaPosterFallback: null,
        anilibriaBackgroundFallback: null,
      );

  ShikimoriAnime toAnime(UnifiedMetadata metadata) => ShikimoriAnime(
    id: metadata.shikimoriId > 0 ? metadata.shikimoriId : metadata.id,
    name: metadata.englishTitle ?? metadata.title,
    russian: metadata.title,
    kind: metadata.kind ?? 'tv',
    score: (metadata.score ?? 0).toString(),
    status: metadata.status ?? 'released',
    episodes: metadata.episodes ?? 0,
    episodesAired: metadata.episodes ?? 0,
    image: ShikimoriImage(
      original: metadata.posterUrl,
      preview: metadata.posterUrl,
      x96: null,
      x48: null,
    ),
    url: '',
    airedOn: metadata.year != null ? '${metadata.year}-01-01' : null,
    releasedOn: null,
  );

  AnimeEpisode toEpisode(UnifiedEpisode episode) => AnimeEpisode(
    id: episode.id,
    ordinal: episode.ordinal,
    name: episode.title,
    hls480: episode.hls480,
    hls720: episode.hls720,
    hls1080: episode.hls1080,
    durationSeconds: episode.duration,
    previewPath: episode.posterUrl,
    openingStart: episode.openingStart,
    openingStop: episode.openingStop,
    endingStart: episode.endingStart,
    endingStop: episode.endingStop,
    sortOrder: episode.ordinal,
    resolverSource: episode.resolverSource,
    resolverId: episode.resolverId,
    embedUrl: episode.embedUrl,
    embedLabel: episode.embedLabel,
    streamHeaders: Map.unmodifiable(episode.streamHeaders),
    subtitles: List.unmodifiable(
      episode.subtitles.map((subtitle) => subtitle.immutableSnapshot()),
    ),
  );

  List<AnimeSource> toSources(
    ShikimoriAnimeDetails anime,
    List<UnifiedSource> sources,
  ) => [
    for (final source in sources)
      if (source.episodes.isNotEmpty) _toAnimeSource(anime, source),
  ];

  AnimeRelease toRelease(int id, UnifiedSource source) {
    final episodes = _sortedEpisodes(source);
    return AnimeRelease(
      id: id,
      alias: '',
      name: source.title,
      englishName: source.title,
      description: '',
      year: null,
      type: null,
      season: null,
      ageRating: null,
      shikimoriRating: null,
      internalRating: null,
      posterPath: source.logoUrl,
      posterThumbPath: source.logoUrl,
      backgroundPath: null,
      isOngoing: false,
      isInProduction: false,
      episodesTotal: episodes.length,
      genres: const [],
      members: const [],
      episodes: episodes,
      publishDay: null,
      blockedByGeo: false,
      blockedByCopyrights: false,
      freshAt: null,
      notification: null,
      shikimoriId: null,
    );
  }

  AnimeSource _toAnimeSource(
    ShikimoriAnimeDetails anime,
    UnifiedSource source,
  ) {
    final episodes = _sortedEpisodes(source);
    final release = AnimeRelease(
      id: anime.id,
      alias: '',
      name: anime.displayTitle,
      englishName: anime.name,
      description: anime.descriptionText,
      year: anime.year,
      type: anime.kind,
      season: null,
      ageRating: anime.rating?.toUpperCase(),
      shikimoriRating: anime.scoreValue,
      internalRating: null,
      posterPath: anime.posterOriginalUrl ?? anime.metadataPoster,
      posterThumbPath: anime.posterUrl,
      backgroundPath: anime.backgroundUrl ?? anime.metadataBackground,
      isOngoing: anime.isOngoing,
      isInProduction: anime.status == 'anons',
      episodesTotal: episodes.length,
      genres: List.unmodifiable(anime.allGenres),
      members: const [],
      episodes: episodes,
      publishDay: null,
      blockedByGeo: false,
      blockedByCopyrights: false,
      freshAt: null,
      notification: null,
      shikimoriId: anime.id,
    );
    final translationIdentity = const TranslationInfo().identity;
    final translationSuffix = source.translation.identity == translationIdentity
        ? ''
        : '_${source.translation.identity}';
    final library = sourceName?.call(source.providerId) ?? source.providerId;
    final voiceover = GenericVoiceover(
      id: '${source.providerId}_${_stableId(source.title)}$translationSuffix',
      title: source.title,
      subtitle: source.subtitle ?? '$library · ${source.title}',
      source: source.providerId,
      sourceName: library,
      // Older caches from these providers put anime frames in the logo field.
      logoUrl:
          const {'kodik', 'hdrezka', 'sameband'}.contains(source.providerId)
          ? null
          : source.logoUrl,
      episodeCount: episodes.length,
      translation: source.translation,
    );

    return AnimeSource(
      id: source.id,
      shikimoriAnime: anime,
      release: release,
      voiceover: voiceover,
      sourceType: source.providerId,
    );
  }

  List<AnimeEpisode> _sortedEpisodes(UnifiedSource source) {
    final episodes = source.episodes.map(toEpisode).toList()
      ..sort((left, right) => left.ordinal.compareTo(right.ordinal));
    return List.unmodifiable(episodes);
  }

  String _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.toLowerCase().codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }
}
