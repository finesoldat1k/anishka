import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/ui/home/models/home_tab.dart';

class HomeViewModel extends ViewModel {
  HomeViewModel({required this._library, required this._settings}) {
    _library.addListener(notifyChanges);
    _settings.addListener(notifyChanges);
  }

  final LibraryStore _library;
  final AppSettingsStore _settings;
  HomeTab _tab = HomeTab.airing;

  HomeTab get tab => _tab;
  AnimeViewMode get mode => _settings.viewMode;

  Map<HomeTab, int> get counts => {
    HomeTab.favorites: _library.countFavorites(),
    HomeTab.watching: _library.countStatus(CollectionStatus.watching),
    HomeTab.planned: _library.countStatus(CollectionStatus.planned),
    HomeTab.completed: _library.countStatus(CollectionStatus.completed),
  };

  List<LibraryEntry> get entries => switch (_tab) {
    HomeTab.airing => const [],
    HomeTab.favorites => _library.favorites(),
    HomeTab.watching => _library.byStatus(CollectionStatus.watching),
    HomeTab.planned => _library.byStatus(CollectionStatus.planned),
    HomeTab.completed => _library.byStatus(CollectionStatus.completed),
  };

  void selectTab(HomeTab value) {
    if (isDisposed || value == _tab) return;
    _tab = value;
    notifyChanges();
  }

  void setMode(AnimeViewMode value) => _settings.setViewMode(value);

  @override
  void dispose() {
    _library.removeListener(notifyChanges);
    _settings.removeListener(notifyChanges);
    super.dispose();
  }
}
