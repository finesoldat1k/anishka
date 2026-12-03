import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_repository.dart';

class FakeAnimeRepository implements AnimeRepository {
  Future<List<ShikimoriAnime>> Function(int page, bool refresh)? popular;
  Future<List<ShikimoriAnime>> Function(String query)? search;
  Future<AnimeWithSources> Function(
    int id,
    bool refresh,
    void Function(AnimeWithSources)? onPartial,
  )?
  details;
  Future<ShikimoriAnimeDetails> Function(
    int id,
    bool refresh,
    String? titleHint,
  )?
  animeDetails;
  Future<AnimeRelease> Function(int id)? loadRelease;
  AnimeWithSources? cached;

  @override
  Future<List<ShikimoriAnime>> getPopular({
    bool refresh = false,
    int limit = 50,
    int page = 1,
    String order = 'popularity',
    String? status,
    String? kind,
  }) => popular!(page, refresh);

  @override
  Future<List<ShikimoriAnime>> searchShikimori(
    String query, {
    bool refresh = false,
  }) => search!(query);

  @override
  AnimeWithSources? cachedAnimeWithSources(int shikimoriId) => cached;

  @override
  Future<AnimeWithSources> getAnimeWithSources(
    int shikimoriId, {
    bool refresh = false,
    String? titleHint,
    void Function(AnimeWithSources partial)? onPartial,
  }) => details!(shikimoriId, refresh, onPartial);

  @override
  Future<ShikimoriAnimeDetails> getShikimoriDetails(
    int id, {
    bool refresh = false,
    String? titleHint,
  }) => animeDetails!(id, refresh, titleHint);

  @override
  Future<AnimeRelease> release(int id, {bool refresh = false}) =>
      loadRelease!(id);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'Unexpected repository call: ${invocation.memberName}',
  );
}
