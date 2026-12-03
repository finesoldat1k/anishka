import 'dart:async';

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
}
