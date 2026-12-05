import 'dart:async';

import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/details/view_models/details_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryStore library;
  late SearchStore history;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    library = LibraryStore(prefs);
    history = SearchStore(prefs);
    addTearDown(library.dispose);
    addTearDown(history.dispose);
  });

  test('a cached full page is available before its refresh finishes', () {
    final cached = animeDetails(1, playable: true);
    final model = DetailsViewModel(
      repository: FakeAnimeRepository()..cached = cached,
      library: library,
      history: history,
      animeId: 1,
    );
    addTearDown(model.dispose);
    expect(model.anime, same(cached));
    expect(model.fullDataLoaded, isTrue);
    expect(model.loading, isFalse);
  });

  test('a refresh invalidates both old partial and full responses', () async {
    final old = Completer<AnimeWithSources>();
    void Function(AnimeWithSources)? oldPartial;
    final repository = FakeAnimeRepository()
      ..details = (_, refresh, onPartial) async {
        if (refresh) return animeDetails(2);
        oldPartial = onPartial;
        return old.future;
      };
    final model = DetailsViewModel(
      repository: repository,
      library: library,
      history: history,
      animeId: 2,
    );
    addTearDown(model.dispose);
    final pending = model.load();
    await model.load(refresh: true);
    oldPartial!(animeDetails(1));
    old.complete(animeDetails(1));
    await pending;
    expect(model.anime!.shikimoriAnime.id, 2);
    expect(model.fullDataLoaded, isTrue);
    expect(history.visited.single.id, 2);
  });

  test('a failed refresh retains the full page and reports a notice', () async {
    final cached = animeDetails(1);
    final repository = FakeAnimeRepository()
      ..cached = cached
      ..details = (_, _, _) async => throw StateError('offline');
    final model = DetailsViewModel(
      repository: repository,
      library: library,
      history: history,
      animeId: 1,
    );
    addTearDown(model.dispose);
    await model.load(refresh: true);
    expect(model.anime, same(cached));
    expect(model.error, isNull);
    expect(model.refreshing, isFalse);
    expect(model.takeNotice(), isNotNull);
  });

  test(
    'preview sections load only while the full request is pending',
    () async {
      final gate = Completer<AnimeWithSources>();
      final preview = animeDetails(1);
      final repository = FakeAnimeRepository()
        ..details = (_, _, onPartial) {
          onPartial?.call(preview);
          return gate.future;
        };
      final model = DetailsViewModel(
        repository: repository,
        library: library,
        history: history,
        animeId: 1,
      );
      addTearDown(model.dispose);

      final loading = model.load();
      expect(model.anime, same(preview));
      expect(model.loading, isFalse);
      expect(model.loadingDetails, isTrue);
      expect(model.fullDataLoaded, isFalse);

      gate.completeError(StateError('sources offline'));
      await loading;
      expect(model.anime, same(preview));
      expect(model.loadingDetails, isFalse);
      expect(model.fullDataLoaded, isFalse);
      expect(model.takeNotice(), isNotNull);
    },
  );

  test('favourite and status commands share the same library snapshot', () {
    final model = DetailsViewModel(
      repository: FakeAnimeRepository()
        ..cached = animeDetails(1, playable: true),
      library: library,
      history: history,
      animeId: 1,
    );
    addTearDown(model.dispose);
    final id = model.librarySnapshot!.libraryId;
    model.toggleFavorite();
    model.selectStatus(CollectionStatus.watching);
    expect(library.isFavorite(id), isTrue);
    expect(library.statusOf(id), CollectionStatus.watching);
  });
}
