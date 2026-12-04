import 'dart:async';

import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/player/view_models/player_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryStore library;
  late PlaybackSettingsStore settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    library = LibraryStore(prefs);
    settings = PlaybackSettingsStore(prefs);
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
  });

  test('a release returned after disposal cannot create a player', () async {
    final response = Completer<AnimeRelease>();
    final model = PlayerViewModel(
      repository: FakeAnimeRepository()..loadRelease = (_) => response.future,
      library: library,
      settings: settings,
      releaseId: 1,
      episodeOrdinal: 1,
      embedSupported: false,
    );
    final pending = model.load();
    model.dispose();
    response.complete(animeDetails(1, playable: true).sources.single.release);
    await pending;
    expect(model.release, isNull);
    expect(model.controller, isNull);
  });

  test('player menu visibility is exposed through the view model', () {
    final model = PlayerViewModel(
      repository: FakeAnimeRepository(),
      library: library,
      settings: settings,
      releaseId: 1,
      episodeOrdinal: 1,
      embedSupported: false,
    );

    expect(model.menuOpen, isFalse);
    model.openMenu();
    expect(model.menuOpen, isTrue);
    expect(model.controlsVisible, isTrue);
    model.closeMenu();
    expect(model.menuOpen, isFalse);
    model.dispose();
  });

  test('embed playback selects episodes and persists progress without a native player', () async {
    final original = animeDetails(1, playable: true).sources.single;
    final source = AnimeSource(
      id: original.id,
      shikimoriAnime: original.shikimoriAnime,
      release: original.release.copyWith(
        episodes: [
          for (final ordinal in [1, 2])
            AnimeEpisode.fromJson({
              'id': '$ordinal',
              'ordinal': ordinal,
              'embed_url': 'https://player.example/$ordinal',
            }),
        ],
      ),
      voiceover: original.voiceover,
      sourceType: original.sourceType,
    );
    final model = PlayerViewModel(
      repository: FakeAnimeRepository(),
      library: library,
      settings: settings,
      releaseId: 1,
      episodeOrdinal: 1,
      embedSupported: true,
      source: source,
    );
    addTearDown(model.dispose);
    await model.load();
    expect(model.isEmbedPlayback, isTrue);
    expect(model.controller, isNull);
    expect(model.episode!.ordinal, 1);
    await model.playEpisode(model.nextEpisode!);
    expect(model.episode!.ordinal, 2);
    expect(library.progressFor(1)!.episode, 2);
  });
}
