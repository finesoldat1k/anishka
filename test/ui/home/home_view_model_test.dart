import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/home/models/home_tab.dart';
import 'package:anishka/ui/home/view_models/home_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'library updates change counts and selected entries without a reload',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final library = LibraryStore(prefs);
      final settings = AppSettingsStore(prefs);
      final model = HomeViewModel(library: library, settings: settings);
      addTearDown(library.dispose);
      addTearDown(settings.dispose);
      final release = animeDetails(1, playable: true).sources.single.release;
      library.toggleFavorite(release);
      model.selectTab(HomeTab.favorites);
      expect(model.counts[HomeTab.favorites], 1);
      expect(model.entries.single.anime.id, release.id);
      model.setMode(AnimeViewMode.list);
      expect(settings.viewMode, AnimeViewMode.list);
      model.dispose();
      // Shared stores remain usable after the screen releases its listeners.
      library.toggleFavorite(release);
      settings.setViewMode(AnimeViewMode.grid);
      expect(library.countFavorites(), 0);
    },
  );
}
