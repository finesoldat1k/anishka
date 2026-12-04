import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/data/services/source_preferences.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/voices/view_models/voiceover_view_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeSourcePreferences preferences;
  late LibraryStore library;
  late PlaybackSettingsStore settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    preferences = _FakeSourcePreferences();
    library = LibraryStore(prefs);
    settings = PlaybackSettingsStore(prefs);
    addTearDown(preferences.dispose);
    addTearDown(library.dispose);
    addTearDown(settings.dispose);
  });

  VoiceoverViewModel createModel({
    SourcePreferences? sourcePreferences,
    AnimeWithSources? anime,
  }) => VoiceoverViewModel(
    repository: FakeAnimeRepository(),
    sourcePreferences: sourcePreferences ?? preferences,
    library: library,
    settings: settings,
    anime: anime ?? animeDetails(1, playable: true),
  );

  test(
    'filtering restores expanded libraries and persists them across views',
    () {
      final model = createModel();
      model.toggleLibrary('anilibria');
      model.setQuery('нет совпадений');
      expect(model.catalog.filteredSources, isEmpty);
      expect(model.expandedLibraries, isEmpty);
      model.resetFilters();
      expect(model.expandedLibraries, {'anilibria'});
      model.dispose();
      final restored = createModel();
      expect(restored.expandedLibraries, {'anilibria'});
      expect(restored.catalog.sources, hasLength(1));
      restored.dispose();
      settings.setVolume(50);
    },
  );

  test('preference changes reorder sources and notify without reloading', () {
    final model = createModel(anime: _animeWithLibraries());
    addTearDown(model.dispose);
    var notifications = 0;
    model.addListener(() => notifications++);
    expect(model.catalog.groups.map((group) => group.id), [
      'anilibria',
      'kodik',
    ]);

    preferences.setOrder(['kodik', 'anilibria']);

    expect(notifications, 1);
    expect(model.catalog.groups.map((group) => group.id), [
      'kodik',
      'anilibria',
    ]);
    expect(model.catalog.sources.first.sourceType, 'kodik');
    expect(model.loading, isFalse);
    expect(model.error, isNull);
  });

  test('voice selection records the source and translation preferences', () {
    final anime = _animeWithLibraries();
    final model = createModel(anime: anime);
    addTearDown(model.dispose);

    model.rememberVoice(anime.sources.last);

    expect(preferences.selections, ['kodik']);
    expect(settings.audioLanguage, AudioLanguagePreference.japanese);
    expect(settings.subtitles, SubtitlePreference.russian);
  });

  test(
    'recording failures do not prevent saving translation preferences',
    () async {
      preferences.selectionError = StateError('storage unavailable');
      final anime = _animeWithLibraries();
      final model = createModel(anime: anime);
      addTearDown(model.dispose);

      model.rememberVoice(anime.sources.last);
      await Future<void>.delayed(Duration.zero);

      expect(preferences.selections, ['kodik']);
      expect(settings.audioLanguage, AudioLanguagePreference.japanese);
      expect(settings.subtitles, SubtitlePreference.russian);
      expect(model.error, isNull);
    },
  );

  test('disposing the model detaches but preserves shared preferences', () {
    final model = createModel();
    expect(preferences.observed, isTrue);

    model.dispose();

    expect(preferences.observed, isFalse);
    preferences.setOrder(['kodik', 'anilibria']);
    expect(preferences.preferredSourceOrder.first, 'kodik');
  });

  test('expanded libraries are isolated between preference instances', () {
    final model = createModel();
    addTearDown(model.dispose);
    model.toggleLibrary('anilibria');
    final otherPreferences = _FakeSourcePreferences();
    addTearDown(otherPreferences.dispose);
    final other = createModel(sourcePreferences: otherPreferences);
    addTearDown(other.dispose);

    expect(model.expandedLibraries, {'anilibria'});
    expect(other.expandedLibraries, isEmpty);
  });
}

AnimeWithSources _animeWithLibraries() {
  final anime = animeDetails(1, playable: true);
  return AnimeWithSources(
    shikimoriAnime: anime.shikimoriAnime,
    sources: [
      ...anime.sources,
      AnimeSource(
        id: 'kodik:1',
        shikimoriAnime: anime.shikimoriAnime,
        release: anime.sources.single.release,
        voiceover: const GenericVoiceover(
          id: 'kodik-voice-1',
          title: 'субтитры',
          subtitle: '',
          source: 'kodik',
          translation: TranslationInfo(
            audioLanguage: MediaLanguage.japanese,
            kind: TranslationKind.subtitles,
            subtitleLanguage: MediaLanguage.russian,
          ),
        ),
        sourceType: 'kodik',
      ),
    ],
  );
}

class _FakeSourcePreferences extends ChangeNotifier
    implements SourcePreferences {
  List<String> _order = const ['anilibria', 'kodik'];
  final selections = <String>[];
  Object? selectionError;

  bool get observed => hasListeners;

  @override
  List<String> get preferredSourceOrder => _order;

  void setOrder(List<String> order) {
    _order = List.unmodifiable(order);
    notifyListeners();
  }

  @override
  Future<void> recordSourceSelection(String id) async {
    selections.add(id);
    if (selectionError case final error?) throw error;
  }
}
