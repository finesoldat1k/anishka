import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_catalog_repository.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/utils/errors.dart';

class OngoingViewModel extends ViewModel {
  OngoingViewModel({required this._repository, this.pageSize = 30});

  final AnimeCatalogRepository _repository;
  final int pageSize;
  List<ShikimoriAnime> _items = const [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _refreshing = false;
  bool _hasMore = true;
  String? _error;
  String? _loadMoreError;

  List<ShikimoriAnime> get items => _items;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get refreshing => _refreshing;
  bool get hasMore => _hasMore;
  String? get error => _error;
  String? get loadMoreError => _loadMoreError;

  Future<void> load({bool refresh = false}) async {
    if (isDisposed) return;
    final generation = beginRequest();
    _refreshing = refresh;
    _loading = !refresh;
    _loadingMore = false;
    _error = null;
    _loadMoreError = null;
    notifyChanges();
    try {
      final items = await _fetchPage(1, refresh: refresh);
      if (!isCurrentRequest(generation)) return;
      final known = <int>{};
      _items = List.unmodifiable(items.where((item) => known.add(item.id)));
      _page = 1;
      _hasMore = items.length >= pageSize;
    } catch (error) {
      if (!isCurrentRequest(generation)) return;
      if (_items.isEmpty) {
        _error = userMessage(error);
      } else {
        publishNotice(userMessage(error));
      }
    } finally {
      if (isCurrentRequest(generation)) {
        _loading = false;
        _refreshing = false;
        notifyChanges();
      }
    }
  }

  Future<void> loadMore({bool retry = false}) async {
    if (isDisposed ||
        _loadingMore ||
        _loading ||
        _refreshing ||
        !_hasMore ||
        (_loadMoreError != null && !retry)) {
      return;
    }
    final generation = requestGeneration;
    final nextPage = _page + 1;
    _loadingMore = true;
    _loadMoreError = null;
    notifyChanges();
    try {
      final items = await _fetchPage(nextPage);
      if (!isCurrentRequest(generation)) return;
      final known = _items.map((anime) => anime.id).toSet();
      final fresh = items.where((anime) => known.add(anime.id)).toList();
      _items = List.unmodifiable([..._items, ...fresh]);
      _page = nextPage;
      _hasMore = items.length >= pageSize && fresh.isNotEmpty;
    } catch (error) {
      if (!isCurrentRequest(generation)) return;
      // Keep the page available for an explicit retry without a scroll loop.
      _loadMoreError = userMessage(error);
    } finally {
      if (isCurrentRequest(generation)) {
        _loadingMore = false;
        notifyChanges();
      }
    }
  }

  Future<List<ShikimoriAnime>> _fetchPage(int page, {bool refresh = false}) =>
      _repository.getPopular(
        refresh: refresh,
        limit: pageSize,
        page: page,
        order: 'popularity',
      );
}
