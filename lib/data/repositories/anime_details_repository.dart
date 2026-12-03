import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';

/// Detail and related-release operations used by detail screens.
abstract interface class AnimeDetailsRepository {
  Future<ShikimoriAnimeDetails> getShikimoriDetails(
    int id, {
    bool refresh = false,
    String? titleHint,
  });

  AnimeWithSources? cachedAnimeWithSources(int shikimoriId);

  Future<AnimeWithSources> getAnimeWithSources(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  });
}
