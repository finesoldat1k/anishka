import 'package:anishka/data/api/metadata/unified_metadata.dart';
import 'package:anishka/data/api/sources/unified_source.dart';
import 'package:anishka/data/mappers/anime_model_mapper.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mapper = AnimeModelMapper();

  test('maps metadata to card and detail models using the canonical id', () {
    const metadata = UnifiedMetadata(
      id: 777,
      shikimoriId: 42,
      title: 'тестовое аниме',
      englishTitle: 'Test Anime',
      description: 'описание',
      year: 2024,
      genres: ['драма'],
      posterUrl: 'https://images.example/poster.jpg',
    );

    final card = mapper.toAnime(metadata);
    final details = mapper.toDetails(metadata);

    expect(card.id, 42);
    expect(card.name, 'Test Anime');
    expect(card.image.original, 'https://images.example/poster.jpg');
    expect(details.id, 42);
    expect(details.descriptionText, 'описание');
    expect(details.metadataYear, 2024);
    expect(details.metadataGenres, ['драма']);
  });

  test('maps and orders source episodes without losing stream metadata', () {
    final anime = ShikimoriAnimeDetails.fromJson({
      'id': 42,
      'name': 'Test Anime',
    });
    const source = UnifiedSource(
      id: 'kodik:42',
      providerId: 'kodik',
      title: 'Studio',
      logoUrl: 'https://images.example/logo.jpg',
      episodes: [
        UnifiedEpisode(
          id: 'episode-2',
          ordinal: 2,
          title: '2',
          hls720: 'https://cdn.example/2.m3u8',
          streamHeaders: {'Referer': 'https://source.example/'},
        ),
        UnifiedEpisode(
          id: 'episode-1',
          ordinal: 1,
          title: '1',
          hls480: 'https://cdn.example/1.m3u8',
        ),
      ],
    );

    final mapped = mapper.toSources(anime, [source]);
    final release = mapper.toRelease(42, source);

    expect(mapped, hasLength(1));
    expect(mapped.single.episodes.map((episode) => episode.ordinal), [1, 2]);
    expect(mapped.single.episodes.last.hls720, 'https://cdn.example/2.m3u8');
    expect(mapped.single.episodes.last.streamHeaders, {
      'Referer': 'https://source.example/',
    });
    expect(mapped.single.voiceover.logoUrl, isNull);
    expect(release.episodeByOrdinal(2)?.streamHeaders, {
      'Referer': 'https://source.example/',
    });
  });
}
