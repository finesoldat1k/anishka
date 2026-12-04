import 'dart:convert';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _historyKey = 'anishka.search.history.v1';
const _visitedKey = 'anishka.search.visited.v1';

void main() {
  late _Preferences preferences;
  late SearchStore store;

  setUp(() {
    preferences = _Preferences();
    store = SearchStore(preferences);
  });
  tearDown(() => store.dispose());

  SearchStore restore(Map<String, Object> values) {
    final restored = SearchStore(_Preferences(values));
    addTearDown(restored.dispose);
    return restored;
  }

  test('restores trimmed unique queries without converting invalid values', () {
    final restored = restore({
      _historyKey: jsonEncode([
        '  Naruto  ',
        null,
        7,
        {},
        ['query'],
        'NARUTO',
        'Bleach',
        ' ',
        'bleach',
      ]),
    });

    expect(restored.history, ['Naruto', 'Bleach']);
  });

  test(
    'restored queries respect the limit before and after another search',
    () {
      final restored = restore({
        _historyKey: jsonEncode([for (var i = 0; i < 30; i++) 'query $i']),
      });

      expect(restored.history, hasLength(20));
      expect(restored.history.first, 'query 0');
      expect(restored.history.last, 'query 19');
      restored.addToHistory('latest');
      expect(restored.history, hasLength(20));
      expect(restored.history.first, 'latest');
      expect(restored.history.last, 'query 18');
    },
  );

  test(
    'restores valid visits independently, deduplicating by route identity',
    () {
      final restored = restore({
        _visitedKey: jsonEncode([
          _visit(1, title: ' latest '),
          null,
          'invalid',
          _visit(0),
          _visit(2, title: ' '),
          _visit(1, title: 'older duplicate'),
          _visit(1, catalog: false),
          _visit(3),
        ]),
      });

      expect(restored.visited.map((item) => (item.id, item.isShikimori)), [
        (1, true),
        (1, false),
        (3, true),
      ]);
      expect(restored.visited.first.title, 'latest');
    },
  );

  test(
    'restored visits are capped without sorting or losing the stored order',
    () {
      final restored = restore({
        _visitedKey: jsonEncode([for (var i = 30; i > 0; i--) _visit(i)]),
      });

      expect(restored.visited, hasLength(20));
      expect(restored.visited.first.id, 30);
      expect(restored.visited.last.id, 11);
      restored.addVisited(_catalog(40));
      expect(restored.visited, hasLength(20));
      expect(restored.visited.last.id, 12);
    },
  );

  for (final key in [_historyKey, _visitedKey]) {
    test('invalid preference values are ignored for $key', () {
      for (final invalid in <Object>[42, false, '{', '{}', 'null', '"text"']) {
        final restored = restore({key: invalid});
        expect(restored.history, isEmpty);
        expect(restored.visited, isEmpty);
      }
    });
  }

  test('a corrupt preference does not hide the other valid collection', () {
    final restored = restore({
      _historyKey: '{',
      _visitedKey: jsonEncode([_visit(1)]),
    });

    expect(restored.history, isEmpty);
    expect(restored.visited.single.id, 1);
  });

  test('catalog and release visits with the same ID survive a restart', () {
    store.addVisited(_catalog(42));
    store.addVisited(_release(42));
    final restored = SearchStore(preferences);
    addTearDown(restored.dispose);

    for (final visits in [store.visited, restored.visited]) {
      expect(visits.map((item) => (item.id, item.isShikimori)), [
        (42, false),
        (42, true),
      ]);
    }
  });

  test(
    'revisiting one route moves it to the front and refreshes its metadata',
    () {
      store.addVisited(_catalog(1));
      store.addVisited(_release(1));
      store.addVisited(_catalog(2));

      store.addVisited(_catalog(1, title: 'updated'));

      expect(store.visited.map((item) => (item.id, item.isShikimori)), [
        (1, true),
        (2, true),
        (1, false),
      ]);
      expect(store.visited.first.title, 'updated');
    },
  );

  test('history reads reuse immutable snapshots until history changes', () {
    store.addToHistory('first');
    final snapshot = store.history;
    expect(store.history, same(snapshot));
    expect(() => snapshot.add('outside'), throwsUnsupportedError);

    store.addVisited(_catalog(1));
    expect(store.history, same(snapshot));
    store.addToHistory('second');

    expect(snapshot, ['first']);
    expect(store.history, ['second', 'first']);
  });

  test('visit reads reuse immutable snapshots until visits change', () {
    store.addVisited(_catalog(1));
    final snapshot = store.visited;
    expect(store.visited, same(snapshot));
    expect(snapshot.clear, throwsUnsupportedError);

    store.addToHistory('query');
    expect(store.visited, same(snapshot));
    store.addVisited(_catalog(2));

    expect(snapshot.single.id, 1);
    expect(store.visited.map((item) => item.id), [2, 1]);
  });

  test('blank queries and empty removals or clears do not write or notify', () {
    var notifications = 0;
    store.addListener(() => notifications++);

    store.addToHistory('  ');
    store.removeFromHistory('missing');
    store.clearHistory();
    store.clearVisited();
    store.clearAll();

    expect(preferences.writes, isEmpty);
    expect(notifications, 0);
  });

  test('the same first query does not write or notify again', () {
    store.addToHistory('Naruto');
    preferences.writes.clear();
    final snapshot = store.history;
    var notifications = 0;
    store.addListener(() => notifications++);

    store.addToHistory('  Naruto  ');

    expect(store.history, same(snapshot));
    expect(preferences.writes, isEmpty);
    expect(notifications, 0);
  });

  test('query matching ignores case while preserving the latest spelling', () {
    store.addToHistory('Naruto');
    store.addToHistory('Bleach');
    store.addToHistory(' NARUTO ');
    expect(store.history, ['NARUTO', 'Bleach']);

    store.removeFromHistory(' naruto ');

    expect(store.history, ['Bleach']);
    expect(jsonDecode(preferences.getString(_historyKey)!), ['Bleach']);
  });

  test('adding items keeps both collections within their limits', () {
    for (var i = 1; i <= 25; i++) {
      store.addToHistory('query $i');
      store.addVisited(_catalog(i));
    }

    expect(store.history, hasLength(20));
    expect(store.history.first, 'query 25');
    expect(store.history.last, 'query 6');
    expect(store.visited, hasLength(20));
    expect(store.visited.first.id, 25);
    expect(store.visited.last.id, 6);
  });

  test('invalid visit IDs and blank titles do not write or notify', () {
    var notifications = 0;
    store.addListener(() => notifications++);

    store.addVisited(_catalog(0));
    store.addVisited(_release(-1));
    store.addVisited(_catalog(1, title: '  '));

    expect(store.visited, isEmpty);
    expect(preferences.writes, isEmpty);
    expect(notifications, 0);
  });

  for (final populated in ['history', 'visited', 'both']) {
    test(
      'clearAll writes only populated collections, populated=$populated',
      () {
        if (populated != 'visited') store.addToHistory('query');
        if (populated != 'history') store.addVisited(_catalog(1));
        preferences.writes.clear();
        var notifications = 0;
        store.addListener(() => notifications++);

        store.clearAll();

        expect(store.history, isEmpty);
        expect(store.visited, isEmpty);
        expect(preferences.writes, [
          if (populated != 'visited') _historyKey,
          if (populated != 'history') _visitedKey,
        ]);
        expect(notifications, 1);
      },
    );
  }

  test('non-finite scores are discarded before persisting a visit', () {
    store.addVisited(_catalog(1, score: 'NaN'));

    expect(store.visited.single.score, isNull);
    expect(
      jsonDecode(preferences.getString(_visitedKey)!).single['score'],
      isNull,
    );
  });

  test('invalid numeric fields cannot break restoration or the next save', () {
    final restored = restore({
      _visitedKey:
          '[{"id":1e999,"title":"invalid"},'
          '{"id":1,"title":"valid","score":"NaN","year":1e999},'
          '{"id":2,"title":"also valid"}]',
    });

    expect(restored.visited.map((item) => item.id), [1, 2]);
    expect(restored.visited.first.score, isNull);
    expect(restored.visited.first.year, isNull);
    expect(() => restored.addVisited(_catalog(3)), returnsNormally);
  });

  test('clearing one collection preserves the other snapshot', () {
    store.addToHistory('query');
    store.addVisited(_catalog(1));
    final visits = store.visited;

    store.clearHistory();

    expect(store.visited, same(visits));
    expect(store.history, isEmpty);
    store.addToHistory('another');
    final history = store.history;
    store.clearVisited();
    expect(store.history, same(history));
    expect(store.visited, isEmpty);
  });
}

Map<String, Object?> _visit(int id, {String? title, bool catalog = true}) => {
  'id': id,
  'title': title ?? 'anime $id',
  'is_shikimori': catalog,
  'visited_at': '2026-01-01T00:00:00.000Z',
};

ShikimoriAnime _catalog(int id, {String? title, String? score}) =>
    ShikimoriAnime.fromJson({
      'id': id,
      'name': title ?? 'anime $id',
      'score': score,
    });

AnimeRelease _release(int id) =>
    AnimeRelease.fromSnapshot({'id': id, 'name': 'release $id'});

class _Preferences extends Fake implements SharedPreferences {
  _Preferences([Map<String, Object> initial = const {}])
    : values = Map.of(initial);

  final Map<String, Object> values;
  final writes = <String>[];

  @override
  Object? get(String key) => values[key];
  @override
  String? getString(String key) => values[key] as String?;
  @override
  Future<bool> setString(String key, String value) async {
    values[key] = value;
    writes.add(key);
    return true;
  }
}
