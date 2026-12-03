import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/voices/view_models/voiceover_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'filtering restores expanded libraries and persists them across views',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final services = AppServices(prefs: prefs);
      final library = LibraryStore(prefs);
      final settings = PlaybackSettingsStore(prefs);
      addTearDown(services.dispose);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      VoiceoverViewModel create() => VoiceoverViewModel(
        repository: FakeAnimeRepository(),
        services: services,
        library: library,
        settings: settings,
        anime: animeDetails(1, playable: true),
      );
      final model = create();
      model.toggleLibrary('anilibria');
      model.setQuery('нет совпадений');
      expect(model.catalog.filteredSources, isEmpty);
      expect(model.expandedLibraries, isEmpty);
      model.resetFilters();
      expect(model.expandedLibraries, {'anilibria'});
      model.dispose();
      final restored = create();
      expect(restored.expandedLibraries, {'anilibria'});
      expect(restored.catalog.sources, hasLength(1));
      restored.dispose();
      settings.setVolume(50);
    },
  );
}
