import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'release cards preserve canonical identity and loaded episode counts',
    () {
      final release = AnimeRelease.fromSnapshot({
        'id': -10,
        'shikimori_id': 10,
        'name': 'Название',
        'poster': 'https://cdn.example/poster.jpg',
        'score': 8.5,
        'year': 2020,
        'age_rating': '16+',
        'episodes_total': 12,
        'is_ongoing': true,
      });
      final card = AnimeCardAdapter(release);

      expect(card.id, -10);
      expect(card.libraryId, 10);
      expect(card.displayTitle, 'название');
      expect(card.posterUrl, 'https://cdn.example/poster.jpg');
      expect(card.score, 8.5);
      expect(card.year, 2020);
      expect(card.ageRating, '16+');
      expect(card.episodeCount, 12);
      expect(card.statusLabel, 'онгоинг');
      expect(card.isOngoing, isTrue);

      final playable = AnimeCardAdapter(
        release.copyWith(
          episodes: [
            AnimeEpisode.fromJson({'id': 'episode-1', 'ordinal': 1}),
          ],
        ),
      );
      expect(playable.episodeCount, 1);
    },
  );

  test(
    'catalog cards prefer Russian titles and the announced episode count',
    () {
      final card = AnimeCardAdapter(
        ShikimoriAnime.fromJson({
          'id': 20,
          'name': 'Title',
          'russian': 'Название',
          'score': '8.2',
          'aired_on': '2021-04-01',
          'status': 'ongoing',
          'episodes': 12,
          'episodes_aired': 3,
          'image': {
            'preview': 'https://cdn.example/preview.jpg',
            'original': 'https://cdn.example/original.jpg',
          },
        }),
      );

      expect(card.id, 20);
      expect(card.libraryId, 20);
      expect(card.displayTitle, 'название');
      expect(card.posterUrl, 'https://cdn.example/preview.jpg');
      expect(card.score, 8.2);
      expect(card.year, 2021);
      expect(card.episodeCount, 12);
      expect(card.ageRating, isNull);
      expect(card.statusLabel, 'выходит');
      expect(card.isOngoing, isTrue);
    },
  );

  test('detail cards preserve age rating and fall back to aired episodes', () {
    final card = AnimeCardAdapter(
      ShikimoriAnimeDetails.fromJson({
        'id': 30,
        'name': 'Title',
        'score': '7.8',
        'aired_on': '2022-04-01',
        'rating': 'r17',
        'status': 'released',
        'episodes': 0,
        'episodes_aired': 8,
      }),
    );

    expect(card.libraryId, 30);
    expect(card.displayTitle, 'title');
    expect(card.score, 7.8);
    expect(card.year, 2022);
    expect(card.episodeCount, 8);
    expect(card.ageRating, 'r17');
    expect(card.statusLabel, 'вышло');
    expect(card.isOngoing, isFalse);
  });

  test('missing catalog metadata stays unknown rather than becoming zero', () {
    for (final anime in [
      ShikimoriAnime.fromJson({'id': 1, 'name': 'Title'}),
      ShikimoriAnimeDetails.fromJson({'id': 1, 'name': 'Title'}),
    ]) {
      final card = AnimeCardAdapter(anime);
      expect(card.displayTitle, 'title');
      expect(card.posterUrl, isNull);
      expect(card.score, isNull);
      expect(card.year, isNull);
      expect(card.episodeCount, isNull);
      expect(card.ageRating, isNull);
    }
  });

  test('unsupported card models are rejected during construction', () {
    expect(() => AnimeCardAdapter(Object()), throwsArgumentError);
  });
}
