import 'dart:async';

import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/search/view_models/search_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SearchStore history;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    history = SearchStore(await SharedPreferences.getInstance());
    addTearDown(history.dispose);
  });

  test(
    'an old response cannot overwrite a newer query or its history',
    () async {
      final old = Completer<List<ShikimoriAnime>>();
      final repository = FakeAnimeRepository()
        ..search = (query) async =>
            query == 'old' ? old.future : [animeCard(2)];
      final model = SearchViewModel(repository: repository, history: history);
      addTearDown(model.dispose);
      final pending = model.submit('old');
      await model.submit('new');
      old.complete([animeCard(1)]);
      await pending;
      expect(model.query, 'new');
      expect(model.results.single.id, 2);
      expect(history.history, ['new']);
    },
  );

  test(
    'filters work without a title and do not add a blank history entry',
    () async {
      final requests = <(String, AnimeSearchFilters)>[];
      final model = SearchViewModel(
        repository: FakeAnimeRepository()
          ..filteredSearch = (query, filters) async {
            requests.add((query, filters));
            return [animeCard(1)];
          },
        history: history,
      );
      addTearDown(model.dispose);
      const filters = AnimeSearchFilters(
        kind: 'movie',
        year: 2020,
        minScore: 7,
      );
      await model.setFilters(filters);
      expect(model.hasSearch, isTrue);
      expect(model.filters, filters);
      expect(requests, [('', filters)]);
      expect(model.results.single.id, 1);
      expect(history.history, isEmpty);
      expect(model.statusText, contains('по фильтрам'));
      await model.setFilters(const AnimeSearchFilters());
      expect(model.hasSearch, isFalse);
      expect(model.results, isEmpty);
      expect(requests, hasLength(1));
    },
  );

  test(
    'changing filters invalidates in-flight results for the same title',
    () async {
      final old = Completer<List<ShikimoriAnime>>();
      final requests = <(String, AnimeSearchFilters)>[];
      final model = SearchViewModel(
        repository: FakeAnimeRepository()
          ..filteredSearch = (query, filters) async {
            requests.add((query, filters));
            return filters.isEmpty ? old.future : [animeCard(2)];
          },
        history: history,
      );
      addTearDown(model.dispose);
      final pending = model.submit('anime');
      const filters = AnimeSearchFilters(status: 'released', genreId: 1);
      await model.setFilters(filters);
      old.complete([animeCard(1)]);
      await pending;
      expect(model.results.single.id, 2);
      expect(model.filters, filters);
      expect(requests, [
        ('anime', const AnimeSearchFilters()),
        ('anime', filters),
      ]);
      expect(history.history, ['anime']);
      model.clear();
      expect(model.filters.isEmpty, isTrue);
      expect(model.hasSearch, isFalse);
    },
  );

  test('clearing invalidates pending successes and errors', () async {
    final response = Completer<List<ShikimoriAnime>>();
    final model = SearchViewModel(
      repository: FakeAnimeRepository()..search = (_) => response.future,
      history: history,
    );
    addTearDown(model.dispose);
    final pending = model.submit('аниме');
    model.clear();
    response.completeError(StateError('offline'));
    await pending;
    expect(model.query, isEmpty);
    expect(model.results, isEmpty);
    expect(model.error, isNull);
    expect(model.loading, isFalse);
    expect(history.history, isEmpty);
  });

  testWidgets('typing debounces, and disposing cancels a scheduled search', (
    tester,
  ) async {
    final queries = <String>[];
    final repository = FakeAnimeRepository()
      ..search = (query) async {
        queries.add(query);
        return [];
      };
    final model = SearchViewModel(repository: repository, history: history);
    model.changeQuery('a');
    await tester.pump(const Duration(milliseconds: 200));
    model.changeQuery('ab');
    await tester.pump(const Duration(milliseconds: 359));
    expect(queries, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(queries, ['ab']);
    model.changeQuery('abc');
    model.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(queries, ['ab']);
  });

  testWidgets('blank submission cancels typing and resets the loading state', (
    tester,
  ) async {
    final queries = <String>[];
    final model = SearchViewModel(
      repository: FakeAnimeRepository()
        ..search = (query) async {
          queries.add(query);
          return [animeCard(1)];
        },
      history: history,
    );
    addTearDown(model.dispose);
    model.changeQuery('pending');

    await model.submit('  ');
    await tester.pump(const Duration(seconds: 1));

    expect(queries, isEmpty);
    expect(model.query, isEmpty);
    expect(model.loading, isFalse);
    expect(model.results, isEmpty);
    expect(history.history, isEmpty);
  });

  test('blank submission invalidates an in-flight search', () async {
    final response = Completer<List<ShikimoriAnime>>();
    final model = SearchViewModel(
      repository: FakeAnimeRepository()..search = (_) => response.future,
      history: history,
    );
    addTearDown(model.dispose);
    final pending = model.submit('old');

    await model.submit('');
    response.complete([animeCard(1)]);
    await pending;

    expect(model.query, isEmpty);
    expect(model.results, isEmpty);
    expect(model.loading, isFalse);
    expect(history.history, isEmpty);
  });

  test(
    'disposed models cannot record results or later visit callbacks',
    () async {
      final response = Completer<List<ShikimoriAnime>>();
      final model = SearchViewModel(
        repository: FakeAnimeRepository()..search = (_) => response.future,
        history: history,
      );
      final pending = model.submit('query');
      model.dispose();
      response.complete([animeCard(1)]);

      await pending;
      model.rememberVisited(animeCard(1));

      expect(model.results, isEmpty);
      expect(history.history, isEmpty);
      expect(history.visited, isEmpty);
    },
  );

  for (final typing in [false, true]) {
    testWidgets(
      'a listener can replace a query before loading, typing=$typing',
      (tester) async {
        final queries = <String>[];
        final model = SearchViewModel(
          repository: FakeAnimeRepository()
            ..search = (query) async {
              queries.add(query);
              return [animeCard(2)];
            },
          history: history,
        );
        addTearDown(model.dispose);
        model.addListener(() {
          if (model.query == 'old' && model.loading) {
            unawaited(model.submit('new'));
          }
        });

        if (typing) {
          model.changeQuery('old');
        } else {
          await model.submit('old');
        }
        await tester.pump(const Duration(seconds: 1));

        expect(queries, ['new']);
        expect(model.query, 'new');
        expect(model.results.single.id, 2);
        expect(history.history, ['new']);
      },
    );
  }

  test(
    'clearing during a loading notification prevents the provider call',
    () async {
      final queries = <String>[];
      final model = SearchViewModel(
        repository: FakeAnimeRepository()
          ..search = (query) async {
            queries.add(query);
            return [];
          },
        history: history,
      );
      addTearDown(model.dispose);
      model.addListener(() {
        if (model.loading) model.clear();
      });

      await model.submit('query');

      expect(queries, isEmpty);
      expect(model.query, isEmpty);
      expect(model.loading, isFalse);
    },
  );
}
