import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/utils/errors.dart';

class EpisodesViewModel extends ViewModel {
  EpisodesViewModel({
    required this._repository,
    required this._library,
    required this.voiceId,
    int? animeId,
    AnimeWithSources? anime,
  }) : animeId = animeId ?? anime?.shikimoriAnime.id,
       _anime = anime;

  final AnimeDetailsRepository _repository;
  final LibraryStore _library;
  final String voiceId;
  final int? animeId;
  AnimeWithSources? _anime;
  bool _loading = false;
  String? _error;

  AnimeWithSources? get anime => _anime;
  bool get loading => _loading;
  String? get error => _error;

  AnimeSource? get source {
    final anime = _anime;
    if (anime == null) return null;
    final direct = anime.sourceForVoice(voiceId);
    if (direct != null) return direct;
    // Older deep links can carry a twice-encoded voice id.
    try {
      return anime.sourceForVoice(Uri.decodeComponent(voiceId));
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  List<AnimeEpisode> get episodes {
    final items = source?.episodes.toList() ?? <AnimeEpisode>[];
    items.sort((a, b) => a.ordinal.compareTo(b.ordinal));
    return List.unmodifiable(items);
  }

  Future<void> load() async {
    if (isDisposed) return;
    final id = animeId;
    if (id == null || id <= 0) {
      _error = 'не удалось определить аниме.';
      notifyChanges();
      return;
    }
    final generation = beginRequest();
    _loading = true;
    _error = null;
    notifyChanges();
    try {
      final anime = await _repository.getAnimeWithSources(id);
      if (!isCurrentRequest(generation)) return;
      _anime = anime;
    } catch (error) {
      if (isCurrentRequest(generation)) _error = userMessage(error);
    } finally {
      if (isCurrentRequest(generation)) {
        _loading = false;
        notifyChanges();
      }
    }
  }

  void rememberEpisode(AnimeEpisode episode) {
    final source = this.source;
    if (source == null) return;
    _library.saveProgress(
      releaseId: source.shikimoriAnime.id,
      episode: episode.ordinal,
      voice: source.voiceover.id,
    );
  }
}
