import 'dart:async';

import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/home/view_models/ongoing_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
  test(
    'search keeps its query and airing filter through paging and refresh',
    () async {
      final repository = FakeAnimeRepository()
        ..popular = (page, _) async => [animeCard(page)];
      final model = OngoingViewModel(
        repository: repository,
        status: 'ongoing',
        pageSize: 1,
      );
      addTearDown(model.dispose);
      await model.submitQuery('  Фрирен  ');
      await model.loadMore();
      await model.load(refresh: true);
      await model.submitQuery('');
      expect(
        repository.catalogRequests.map(
          (request) => (request.query, request.page, request.status),
        ),
        [
          ('Фрирен', 1, 'ongoing'),
          ('Фрирен', 2, 'ongoing'),
          ('Фрирен', 1, 'ongoing'),
          ('', 1, 'ongoing'),
        ],
      );
      expect(model.query, isEmpty);
      expect(model.items.single.id, 1);
    },
  );

  test(
    'typing invalidates an older page before the search delay expires',
    () async {
      final oldPage = Completer<List<ShikimoriAnime>>();
      final repository = FakeAnimeRepository()
        ..popular = (page, _) async =>
            page == 1 ? [animeCard(1)] : oldPage.future;
      final model = OngoingViewModel(
        repository: repository,
        status: 'ongoing',
        pageSize: 1,
      );
      addTearDown(model.dispose);
      await model.load();
      final loadingMore = model.loadMore();
      model.changeQuery('new');
      oldPage.complete([animeCard(2)]);
      await loadingMore;
      expect(model.items, isEmpty);
      expect(model.loading, isTrue);
      expect(model.loadingMore, isFalse);
      repository.popular = (_, _) async => [animeCard(20)];
      await model.submitQuery('new');
      expect(model.items.single.id, 20);
      expect(model.query, 'new');
    },
  );

  test('an older search error cannot overwrite a newer query', () async {
    final old = Completer<List<ShikimoriAnime>>();
    final repository = FakeAnimeRepository();
    repository.popular = (_, _) async =>
        repository.catalogRequests.last.query == 'old'
        ? old.future
        : [animeCard(2)];
    final model = OngoingViewModel(repository: repository, status: 'ongoing');
    addTearDown(model.dispose);
    final pending = model.submitQuery('old');
    await model.submitQuery('new');
    old.completeError(StateError('offline'));
    await pending;
    expect(model.items.single.id, 2);
    expect(model.query, 'new');
    expect(model.error, isNull);
    expect(model.loading, isFalse);
  });

  testWidgets('typing debounces and Enter cancels the pending search timer', (
    tester,
  ) async {
    final repository = FakeAnimeRepository()..popular = (_, _) async => [];
    final model = OngoingViewModel(repository: repository, status: 'ongoing');
    model.changeQuery('a');
    await tester.pump(const Duration(milliseconds: 200));
    model.changeQuery('ab');
    await tester.pump(const Duration(milliseconds: 299));
    expect(repository.catalogRequests, isEmpty);
    await model.submitQuery('ab');
    await tester.pump(const Duration(seconds: 1));
    expect(repository.catalogRequests.map((request) => request.query), ['ab']);
    model.changeQuery('abc');
    model.dispose();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.catalogRequests, hasLength(1));
  });

  test(
    'failed first page waits for retry instead of requesting page two',
    () async {
      final repository = FakeAnimeRepository()
        ..popular = (_, _) async => throw StateError('offline');
      final model = OngoingViewModel(repository: repository);
      addTearDown(model.dispose);
      await model.load();
      expect(model.error, isNotNull);
      await model.loadMore();
      expect(repository.catalogRequests.map((request) => request.page), [1]);
      repository.popular = (_, _) async => [animeCard(1)];
      await model.load();
      expect(model.items.single.id, 1);
      expect(model.error, isNull);
      expect(repository.catalogRequests.map((request) => request.page), [1, 1]);
    },
  );

  test(
    'airing filter applies to initial load, pagination and refresh',
    () async {
      final repository = FakeAnimeRepository()
        ..popular = (page, _) async => [animeCard(page)];
      final model = OngoingViewModel(
        repository: repository,
        pageSize: 1,
        status: 'ongoing',
      );
      addTearDown(model.dispose);
      await model.load();
      await model.loadMore();
      await model.load(refresh: true);
      expect(repository.catalogRequests.map((request) => request.page), [
        1,
        2,
        1,
      ]);
      expect(
        repository.catalogRequests.every(
          (request) => request.status == 'ongoing',
        ),
        isTrue,
      );
      expect(model.items.single.id, 1);
    },
  );

  test(
    'refresh invalidates a page still loading from the old catalog',
    () async {
      final oldPage = Completer<List<ShikimoriAnime>>();
      final repository = FakeAnimeRepository()
        ..popular = (page, refresh) async {
          if (refresh) return [animeCard(10), animeCard(11)];
          if (page == 2) return oldPage.future;
          return [animeCard(1), animeCard(2)];
        };
      final model = OngoingViewModel(repository: repository, pageSize: 2);
      addTearDown(model.dispose);
      await model.load();
      final loadingMore = model.loadMore();
      await model.load(refresh: true);
      oldPage.complete([animeCard(3), animeCard(4)]);
      await loadingMore;
      expect(model.items.map((item) => item.id), [10, 11]);
      expect(model.loadingMore, isFalse);
      expect(model.refreshing, isFalse);
      expect(model.hasMore, isTrue);
    },
  );

  test('paging deduplicates both incoming and existing entries', () async {
    final repository = FakeAnimeRepository()
      ..popular = (page, _) async => page == 1
          ? [animeCard(1), animeCard(1), animeCard(2)]
          : [animeCard(2), animeCard(3), animeCard(3)];
    final model = OngoingViewModel(repository: repository, pageSize: 3);
    addTearDown(model.dispose);
    await model.load();
    await model.loadMore();
    expect(model.items.map((item) => item.id), [1, 2, 3]);
    expect(() => model.items.clear(), throwsUnsupportedError);
  });

  test('paging failure preserves entries and stops scroll retries', () async {
    var calls = 0;
    final repository = FakeAnimeRepository()
      ..popular = (page, _) async {
        calls++;
        if (page > 1 && calls == 2) throw StateError('offline');
        if (page == 2) return [animeCard(2)];
        return [animeCard(1)];
      };
    final model = OngoingViewModel(repository: repository, pageSize: 1);
    addTearDown(model.dispose);
    await model.load();
    await model.loadMore();
    await model.loadMore();
    expect(calls, 2);
    expect(model.items.single.id, 1);
    expect(model.hasMore, isTrue);
    expect(model.loadMoreError, isNotNull);

    await model.loadMore(retry: true);
    expect(calls, 3);
    expect(model.items.map((item) => item.id), [1, 2]);
    expect(model.loadMoreError, isNull);
    expect(repository.catalogRequests.map((request) => request.page), [
      1,
      2,
      2,
    ]);
  });

  test(
    'catalog keeps paging across all statuses until the provider ends',
    () async {
      final repository = FakeAnimeRepository()
        ..popular = (page, _) async =>
            page <= 12 ? [animeCard(page * 2 - 1), animeCard(page * 2)] : [];
      final model = OngoingViewModel(repository: repository, pageSize: 2);
      addTearDown(model.dispose);
      await model.load();
      for (var page = 2; page <= 14; page++) {
        await model.loadMore();
      }
      expect(model.items, hasLength(24));
      expect(model.hasMore, isFalse);
      expect(
        repository.catalogRequests.map((request) => request.page),
        List.generate(13, (index) => index + 1),
      );
      expect(
        repository.catalogRequests.every((request) => request.status == null),
        isTrue,
      );
    },
  );

  test(
    'concurrent scroll events share a page and repeated pages stop',
    () async {
      final response = Completer<List<ShikimoriAnime>>();
      final repository = FakeAnimeRepository()
        ..popular = (page, _) async =>
            page == 1 ? [animeCard(1)] : response.future;
      final model = OngoingViewModel(repository: repository, pageSize: 1);
      addTearDown(model.dispose);
      await model.load();
      final pending = model.loadMore();
      await model.loadMore();
      expect(repository.catalogRequests, hasLength(2));
      response.complete([animeCard(1)]);
      await pending;
      await model.loadMore();
      expect(model.items.single.id, 1);
      expect(model.hasMore, isFalse);
      expect(repository.catalogRequests, hasLength(2));
    },
  );

  test('closing the view invalidates a pending load', () async {
    final response = Completer<List<ShikimoriAnime>>();
    final model = OngoingViewModel(
      repository: FakeAnimeRepository()..popular = (_, _) => response.future,
    );
    final pending = model.load();
    model.dispose();
    response.complete([animeCard(1)]);
    await pending;
    expect(model.items, isEmpty);
  });
}
