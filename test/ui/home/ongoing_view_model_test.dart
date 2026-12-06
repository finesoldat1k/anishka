import 'dart:async';

import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/home/view_models/ongoing_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/anime_fixtures.dart';
import '../../support/fake_anime_repository.dart';

void main() {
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
