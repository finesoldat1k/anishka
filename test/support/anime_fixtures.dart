import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/models/voiceover.dart';

ShikimoriAnime animeCard(int id) =>
    ShikimoriAnime.fromJson({'id': id, 'name': 'аниме $id'});

AnimeWithSources animeDetails(
  int id, {
  List<ShikimoriAnime> related = const [],
  bool playable = false,
}) {
  final details = ShikimoriAnimeDetails.fromJson({
    'id': id,
    'name': 'аниме $id',
  });
  return AnimeWithSources(
    shikimoriAnime: details,
    related: related,
    sources: [
      if (playable)
        AnimeSource(
          id: 'source-$id',
          shikimoriAnime: details,
          release:
              AnimeRelease.fromSnapshot({
                'id': id,
                'name': 'аниме $id',
                'shikimori_id': id,
              }).copyWith(
                episodes: [
                  AnimeEpisode.fromJson({
                    'id': '$id-1',
                    'ordinal': 1,
                    'hls_720': 'https://cdn.example/1.m3u8',
                  }),
                ],
              ),
          voiceover: GenericVoiceover(
            id: 'voice-$id',
            title: 'студия',
            subtitle: '',
            source: 'anilibria',
          ),
          sourceType: 'anilibria',
        ),
    ],
  );
}
