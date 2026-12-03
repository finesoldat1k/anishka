import 'dart:async';

import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/related/view_models/related_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  test('a newer refresh owns the related list and its title', () async {
    final old = Completer<AnimeWithSources>();
    final repository = FakeAnimeRepository()
      ..details = (_, refresh, _) async =>
          refresh ? animeDetails(2, related: [animeCard(3)]) : old.future;
    final model = RelatedViewModel(repository: repository, animeId: 2);
    addTearDown(model.dispose);
    final pending = model.load();
    await model.load(refresh: true);
    old.complete(animeDetails(1, related: [animeCard(4)]));
    await pending;
    expect(model.title, 'аниме 2');
    expect(model.items.single.id, 3);
    expect(() => model.items.clear(), throwsUnsupportedError);
  });

  test('loads and caches each related description in the view model', () async {
    final response = Completer<ShikimoriAnimeDetails>();
    var calls = 0;
    final repository = FakeAnimeRepository()
      ..animeDetails = (id, _, _) {
        calls++;
        expect(id, 3);
        return response.future;
      };
    final model = RelatedViewModel(repository: repository);
    addTearDown(model.dispose);
    final anime = animeCard(3);

    model.loadDescription(anime);
    model.loadDescription(anime);

    expect(calls, 1);
    expect(model.descriptionLoadingFor(anime), isTrue);
    response.complete(
      ShikimoriAnimeDetails.fromJson({
        'id': 3,
        'name': 'аниме 3',
        'description': '<b>краткое описание</b>',
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(model.descriptionFor(anime), 'краткое описание');
    expect(model.descriptionLoadingFor(anime), isFalse);
    model.loadDescription(anime);
    expect(calls, 1);
  });

  test('ignores a description response after disposal', () async {
    final response = Completer<ShikimoriAnimeDetails>();
    final repository = FakeAnimeRepository()
      ..animeDetails = (_, _, _) => response.future;
    final model = RelatedViewModel(repository: repository);
    final anime = animeCard(3);
    model.loadDescription(anime);
    model.dispose();

    response.complete(
      ShikimoriAnimeDetails.fromJson({
        'id': 3,
        'name': 'аниме 3',
        'description': 'описание',
      }),
    );
    await Future<void>.delayed(Duration.zero);

    expect(model.descriptionFor(anime), isNull);
  });
}
