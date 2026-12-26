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

  test('search is scoped to the active library, manual selection is local', () {
    final model = createModel(anime: _animeWithLibraries());
    model.setLibrary('anilibria');
    model.setQuery('нет совпадений');
    expect(model.catalog.choices, isEmpty);
    expect(model.catalog.selectedId, 'anilibria');
    model.setQuery('');
    expect(model.catalog.choices.single.source.sourceType, 'anilibria');
    model.setLibrary('kodik');
    expect(model.catalog.selectedId, 'kodik');
    expect(model.catalog.language, MediaLanguage.japanese);
    model.dispose();
    final restored = createModel();
    expect(restored.catalog.selectedId, 'anilibria');
    expect(restored.catalog.choices, hasLength(1));
    restored.dispose();
    settings.setVolume(50);
  });

  test('preference changes reorder sources and notify without reloading', () {
    final model = createModel(anime: _animeWithLibraries());
    addTearDown(model.dispose);
    var notifications = 0;
    model.addListener(() => notifications++);
    expect(model.catalog.libraries.map((group) => group.id), [
      'anilibria',
      'kodik',
    ]);

    preferences.setOrder(['kodik', 'anilibria']);

    expect(notifications, 1);
    expect(model.catalog.libraries.map((group) => group.id), [
      'kodik',
      'anilibria',
    ]);
    expect(model.catalog.choices.first.source.sourceType, 'kodik');
    model.setLibrary('anilibria');
    preferences.setOrder(['kodik', 'anilibria']);
    expect(model.catalog.selectedId, 'anilibria');
    expect(model.loading, isFalse);
    expect(model.failures, isEmpty);
  });

  for (final searching in [false, true]) {
    test(
      'late saved library only takes priority before search: $searching',
      () async {
        final anime = _animeWithLibraries();
        library.saveProgress(releaseId: 1, episode: 1, voice: 'kodik-voice-1');
        final model = VoiceoverViewModel(
          repository: FakeAnimeRepository()..details = (_, _, _) async => anime,
          sourcePreferences: preferences,
          library: library,
          settings: settings,
          anime: animeDetails(1, playable: true),
        );
        addTearDown(model.dispose);
        expect(model.catalog.selectedId, 'anilibria');
        if (searching) model.setQuery('студия');
        await model.load();

        expect(model.catalog.selectedId, searching ? 'anilibria' : 'kodik');
        expect(model.catalog.libraries.first.id, 'anilibria');
        expect(preferences.selections, isEmpty);
        expect(settings.voiceLanguage, MediaLanguage.russian);
      },
    );
  }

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
    'manifest labels and unselected tracks never expand the search scope',
    () {
      final model = createModel(anime: _animeWithLibraries());
      addTearDown(model.dispose);
      model.setQuery('медиатека');
      expect(model.catalog.choices, isEmpty);
      expect(model.catalog.libraries.last.name, 'медиатека студии');
      model.setLibrary('kodik');
      model.setQuery('субтитры');
      final source = model.catalog.choices.single.source;
      expect(source.libraryName, 'Медиатека Студии');
      expect(source.sourceType, 'kodik');
      model.rememberVoice(source);
      expect(preferences.selections, ['kodik']);
    },
  );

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
      expect(model.failures, isEmpty);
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

  test('default and manual language selections stay independent of the player and of source order', () {
    final anime = animeDetails(1, playable: true);
    final original = anime.sources.single;
    AnimeSource track(
      String id,
      String provider,
      String title,
      int count, {
      bool sub = false,
    }) => AnimeSource(
      id: id,
      shikimoriAnime: anime.shikimoriAnime,
      sourceType: provider,
      release: original.release.copyWith(
        episodes: List.filled(count, original.episodes.single),
      ),
      voiceover: GenericVoiceover(
        id: id,
        title: title,
        source: provider,
        subtitle: '',
        translation: sub
            ? const TranslationInfo(
                kind: TranslationKind.subtitles,
                audioLanguage: MediaLanguage.japanese,
              )
            : const TranslationInfo(),
      ),
    );
    final model = createModel(
      anime: AnimeWithSources(
        shikimoriAnime: anime.shikimoriAnime,
        sources: [
          track('a', 'yani', 'AniDub', 12),
          track('b', 'kodik', 'АниДуб', 13),
          track('c', 'kodik', 'AniDub', 5, sub: true),
          track('d', 'yani', 'aaa', 9),
        ],
      ),
    );
    addTearDown(model.dispose);
    expect(model.catalog.selectedId, 'kodik');
    expect(model.catalog.sourceCount, 4);
    expect(model.catalog.libraries.map((l) => l.count), [2, 2]);
    expect(model.catalog.choices.single.source.id, 'b');
    settings.setVoiceLanguage(MediaLanguage.japanese);
    expect(model.catalog.choices.single.source.id, 'c');
    model.setLanguage(MediaLanguage.russian);
    expect(model.catalog.choices.single.source.id, 'b');
    model.setLibrary('yani');
    library.saveProgress(releaseId: 1, episode: 7, voice: 'a');
    expect(model.catalog.choices.first.source.id, 'a');
    expect(model.catalog.choices.first.lastEpisode, 7);
    model.setQuery('анидуб');
    expect(model.catalog.choices.single.source.id, 'a');
    model.rememberVoice(model.catalog.choices.single.source);
    expect(settings.voiceLanguage, MediaLanguage.japanese);
    model.setLibrary('kodik');
    expect(model.catalog.choices.single.source.id, 'b');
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
          sourceName: 'Медиатека Студии',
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
  @override
  int sourceRevision = 0;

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
