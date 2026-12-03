import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/episodes/view_models/episodes_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('selecting an episode stores progress for the chosen source', () async {
    SharedPreferences.setMockInitialValues({});
    final library = LibraryStore(await SharedPreferences.getInstance());
    addTearDown(library.dispose);
    final anime = animeDetails(1, playable: true);
    final model = EpisodesViewModel(
      repository: FakeAnimeRepository(),
      library: library,
      voiceId: 'voice-1',
      anime: anime,
    );
    addTearDown(model.dispose);
    model.rememberEpisode(model.episodes.single);
    final progress = library.progressFor(model.source!.release.id)!;
    expect(progress.voice, 'voice-1');
    expect(progress.episode, 1);
  });

  test(
    'a malformed voice id produces a missing source instead of throwing',
    () async {
      SharedPreferences.setMockInitialValues({});
      final library = LibraryStore(await SharedPreferences.getInstance());
      addTearDown(library.dispose);
      final model = EpisodesViewModel(
        repository: FakeAnimeRepository(),
        library: library,
        voiceId: '%ZZ',
        anime: animeDetails(1, playable: true),
      );
      addTearDown(model.dispose);
      expect(model.source, isNull);
      expect(model.episodes, isEmpty);
    },
  );
}
