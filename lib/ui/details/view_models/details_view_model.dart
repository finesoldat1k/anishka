import 'dart:async';

import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/repositories/anime_details_repository.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/view_models/view_model.dart';
import 'package:anishka/utils/errors.dart';

class DetailsViewModel extends ViewModel {
  DetailsViewModel({
    required AnimeDetailsRepository repository,
    required this._library,
    required this._history,
    required this.animeId,
    this.preview,
  }) : _repository = repository {
    _library.recordOpened(animeId);
    _anime = repository.cachedAnimeWithSources(animeId);
    _fullDataLoaded = _anime != null;
    if (_anime == null && preview != null) {
      _anime = AnimeWithSources(
        shikimoriAnime: preview!.toDetailsPreview(),
        sources: const [],
      );
    }
    _loading = _anime == null;
  }

  final AnimeDetailsRepository _repository;
  final LibraryStore _library;
  final SearchStore _history;
  final int animeId;
  final ShikimoriAnime? preview;
  AnimeWithSources? _anime;
  bool _loading = true;
  bool _fullDataLoaded = false;
  bool _requestPending = false;
  bool _refreshing = false;
  bool _visitedSaved = false;
  bool _resuming = false;
  String? _error;

  AnimeWithSources? get anime => _anime;
  bool get loading => _loading;
  bool get fullDataLoaded => _fullDataLoaded;
  bool get loadingDetails => _requestPending && !_fullDataLoaded;
  bool get refreshing => _refreshing;
  bool get resuming => _resuming;
  String? get error => _error;

  AnimeRelease? get librarySnapshot {
    final anime = _anime;
    if (anime == null) return null;
    final release =
        anime.defaultSource?.release ??
        AnimeRelease.fromShikimoriDetails(anime.shikimoriAnime);
    return release.shikimoriId == animeId
        ? release
        : release.copyWith(shikimoriId: animeId);
  }

  /// A tap can arrive while the card still has only base metadata. Use the
  /// shared lookup and proceed as soon as the saved provider has answered.
  Future<AnimeWithSources?> sourcesForPlayback(int revision) async {
    final current = _anime;
    final saved = _library.progressFor(animeId);
    if (current == null || saved == null) return current;
    bool isFresh(AnimeWithSources data) =>
        data.sourceRevision == null || data.sourceRevision == revision;
    if (isFresh(current) && current.hasEpisodes) return current;
    _resuming = true;
    notifyChanges();
    StreamSubscription<AnimeWithSources>? subscription;
    try {
      final pending = _repository.getAnimeWithSources(animeId);
      final repository = _repository;
      if (repository is! AnimeSourcePrefetcher) return await pending;
      final ready = Completer<AnimeWithSources>();
      subscription = (repository as AnimeSourcePrefetcher)
          .sourceProgress(animeId)
          .listen((data) {
            if (ready.isCompleted || !isFresh(data)) return;
            final source = data.sourceForVoice(saved.voice);
            if (source != null &&
                saved.continuationIn(source.episodes) != null) {
              ready.complete(data);
            }
          });
      return await Future.any([pending, ready.future]);
    } catch (_) {
      // The picker owns the error and retry UI if the source is unavailable.
      return null;
    } finally {
      unawaited(subscription?.cancel());
      _resuming = false;
      notifyChanges();
    }
  }

  Future<void> load({bool refresh = false}) async {
    if (isDisposed) return;
    _prefetchSources();
    final generation = beginRequest();
    _requestPending = true;
    _refreshing = refresh;
    _loading = _anime == null;
    _error = null;
    notifyChanges();
    try {
      final full = await _repository.getAnimeWithSources(
        animeId,
        refresh: refresh,
        titleHint: preview?.displayTitle,
        onPartial: refresh
            ? null
            : (partial) {
                if (!isCurrentRequest(generation)) return;
                _rememberVisited(partial.shikimoriAnime);
                _anime = partial;
                _loading = false;
                _fullDataLoaded = false;
                notifyChanges();
              },
      );
      if (!isCurrentRequest(generation)) return;
      _rememberVisited(full.shikimoriAnime);
      _anime = full;
      if (full.defaultSource != null) _library.syncSnapshot(librarySnapshot!);
      _fullDataLoaded = true;
    } catch (error) {
      if (!isCurrentRequest(generation)) return;
      if (_anime == null) {
        _error = userMessage(error);
      } else {
        publishNotice(userMessage(error));
      }
    } finally {
      if (isCurrentRequest(generation)) {
        _requestPending = false;
        _loading = false;
        _refreshing = false;
        notifyChanges();
      }
    }
  }

  void _prefetchSources() {
    if (_anime?.hasEpisodes == true) return;
    if (_repository is! AnimeSourcePrefetcher) return;
    final prefetcher = _repository as AnimeSourcePrefetcher;
    unawaited(
      prefetcher
          .prefetchAnimeSources(animeId, titleHint: preview?.displayTitle)
          .catchError((Object _) {}),
    );
  }

  void _rememberVisited(ShikimoriAnimeDetails details) {
    if (_visitedSaved) return;
    _visitedSaved = true;
    _history.addVisited(details);
  }

  void toggleFavorite() {
    final release = librarySnapshot;
    if (release == null) return;
    _library.toggleFavorite(release);
    notifyChanges();
  }

  void selectStatus(CollectionStatus? status) {
    final release = librarySnapshot;
    if (release == null) return;
    _library.setStatus(release, status);
    notifyChanges();
  }
}
