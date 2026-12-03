import 'dart:async';

import 'package:anishka/data/models/anime_source.dart';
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
}
