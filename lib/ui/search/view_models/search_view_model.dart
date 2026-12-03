import 'dart:async';

import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_catalog_repository.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/utils/errors.dart';
import 'package:anishka/utils/format.dart';

class SearchViewModel extends ViewModel {
  SearchViewModel({
    required this._repository,
    required this._history,
    this.debounceDuration = const Duration(milliseconds: 360),
  });

  static const suggestions = [
    'магическая битва',
    'атака титанов',
    'фрирен',
    'человек-бензопила',
    'клинок, рассекающий демонов',
  ];

  final AnimeCatalogRepository _repository;
  final SearchStore _history;
  final Duration debounceDuration;
  Timer? _debounce;
  String _query = '';
  bool _loading = false;
  String? _error;
  List<ShikimoriAnime> _results = const [];

  String get query => _query;
  bool get loading => _loading;
  String? get error => _error;
  List<ShikimoriAnime> get results => _results;

  String get statusText {
    if (_query.isEmpty) return 'поиск по каталогу';
    final query = _query.toLowerCase();
    if (_loading) return 'ищем «$query»';
    if (_error != null) return 'не удалось выполнить поиск';
    return '${releasesLabel(_results.length)} по запросу «$query»';
  }

  void changeQuery(String value) {
    if (isDisposed) return;
    _debounce?.cancel();
    final generation = beginRequest();
    final query = value.trim();
    if (query.isEmpty) {
      clear();
      return;
    }
    _query = query;
    _loading = true;
    _error = null;
    notifyChanges();
    _debounce = Timer(debounceDuration, () => _run(query, generation));
  }

  Future<void> submit(String value) async {
    if (isDisposed) return;
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) return;
    final generation = beginRequest();
    _query = query;
    _loading = true;
    _error = null;
    notifyChanges();
    await _run(query, generation);
  }

  void clear() {
    if (isDisposed) return;
    _debounce?.cancel();
    beginRequest();
    _query = '';
    _loading = false;
    _error = null;
    _results = const [];
    notifyChanges();
  }

  Future<void> _run(String query, int generation) async {
    try {
      final results = await _repository.searchShikimori(query);
      if (!isCurrentRequest(generation)) return;
      _results = List.unmodifiable(results);
      _loading = false;
      _error = null;
      notifyChanges();
      if (isCurrentRequest(generation)) _history.addToHistory(query);
    } catch (error) {
      if (!isCurrentRequest(generation)) return;
      _results = const [];
      _loading = false;
      _error = userMessage(error);
      notifyChanges();
    }
  }

  void rememberVisited(ShikimoriAnime anime) => _history.addVisited(anime);

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
