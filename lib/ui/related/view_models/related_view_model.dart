import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_repository.dart';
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

  final AnimeRepository _repository;
  final int? animeId;
  List<ShikimoriAnime> _items;
  String? _title;
  bool _loading = false;
  String? _error;

  List<ShikimoriAnime> get items => _items;
  String? get title => _title;
  bool get loading => _loading;
  String? get error => _error;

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

  Future<String?> loadDescription(ShikimoriAnime anime) async {
    final details = await _repository.getShikimoriDetails(anime.id);
    final cleaned = cleanAnimeDescription(details.descriptionText);
    if (cleaned.isEmpty) return null;
    return cleaned.length > 200 ? '${cleaned.substring(0, 200)}…' : cleaned;
  }
}
