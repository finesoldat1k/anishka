import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/utils/description.dart';
import 'package:anishka/utils/errors.dart';

class RelatedViewModel extends ViewModel {
  RelatedViewModel({
    required this._repository,
    this.animeId,
    List<ShikimoriAnime> items = const [],
    this._title,
  }) : _items = List.unmodifiable(items);

  final AnimeDetailsRepository _repository;
  final int? animeId;
  List<ShikimoriAnime> _items;
  String? _title;
  bool _loading = false;
  String? _error;
  final _descriptions = <int, String?>{};
  final _descriptionLoading = <int>{};
  final _descriptionLoaded = <int>{};

  List<ShikimoriAnime> get items => _items;
  String? get title => _title;
  bool get loading => _loading;
  String? get error => _error;

  String? descriptionFor(ShikimoriAnime anime) => _descriptions[anime.id];

  bool descriptionLoadingFor(ShikimoriAnime anime) =>
      !_descriptionLoaded.contains(anime.id);

  Future<void> load({bool refresh = false}) async {
    final id = animeId;
    if (isDisposed || id == null || id <= 0) return;
    final generation = beginRequest();
    _loading = true;
    _error = null;
    notifyChanges();
    try {
      final anime = await _repository.getAnimeWithSources(id, refresh: refresh);
      if (!isCurrentRequest(generation)) return;
      _items = List.unmodifiable(anime.related);
      _title ??= anime.displayTitle;
    } catch (error) {
      if (isCurrentRequest(generation)) _error = userMessage(error);
    } finally {
      if (isCurrentRequest(generation)) {
        _loading = false;
        notifyChanges();
      }
    }
  }

  void loadDescription(ShikimoriAnime anime) {
    if (isDisposed ||
        _descriptionLoaded.contains(anime.id) ||
        !_descriptionLoading.add(anime.id)) {
      return;
    }
    _loadDescription(anime);
  }

  Future<void> _loadDescription(ShikimoriAnime anime) async {
    try {
      final details = await _repository.getShikimoriDetails(anime.id);
      if (isDisposed) return;
      final cleaned = cleanAnimeDescription(details.descriptionText);
      _descriptions[anime.id] = cleaned.isEmpty
          ? null
          : cleaned.length > 200
          ? '${cleaned.substring(0, 200)}…'
          : cleaned;
    } catch (_) {
      if (isDisposed) return;
      _descriptions[anime.id] = null;
    } finally {
      if (!isDisposed) {
        _descriptionLoading.remove(anime.id);
        _descriptionLoaded.add(anime.id);
        notifyChanges();
      }
    }
  }
}
