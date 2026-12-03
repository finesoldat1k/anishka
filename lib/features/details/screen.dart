import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_release.dart';
import '../../core/models/anime_source.dart';
import '../../core/models/shikimori_anime.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/search_store.dart';
import '../../core/utils/errors.dart';
import '../../ui/widgets/app_page.dart';
import 'widgets/content.dart';
import 'widgets/sections.dart';
import '../related/screen.dart';

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, required this.shikimoriId, this.preview});

  final int shikimoriId;

  /// Compact search/home result used for instant first paint.
  final ShikimoriAnime? preview;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  late final UnifiedRepository _repository;
  AnimeWithSources? _anime;
  bool _loading = true;
  bool _fullDataLoaded = false;
  bool _refreshing = false;
  String? _error;
  bool _visitedSaved = false;

  @override
  void initState() {
    super.initState();
    _repository = context.read<AppServices>().repository;
    final preview = widget.preview;
    final cached = _repository.cachedAnimeWithSources(widget.shikimoriId);
    if (cached != null) {
      _anime = cached;
      _loading = false;
    } else if (preview != null) {
      _anime = AnimeWithSources(
        shikimoriAnime: preview.toDetailsPreview(),
        sources: const [],
        related: const [],
      );
      _loading = false;
    }
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      setState(() => _refreshing = true);
    } else if (_anime == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final full = await _repository.getAnimeWithSources(
        widget.shikimoriId,
        refresh: refresh,
        titleHint: widget.preview?.displayTitle,
        // During pull-to-refresh keep the current full page on screen instead
        // of replacing it with an empty partial result.
        onPartial: refresh
            ? null
            : (partial) {
                if (!mounted) return;
                _applyBase(partial.shikimoriAnime);
              },
      );
      if (!mounted) return;
      _applyFull(full.shikimoriAnime, full);
    } catch (error) {
      if (!mounted) return;
      if (_anime == null) {
        setState(() => _error = userMessage(error));
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  void _applyBase(ShikimoriAnimeDetails details) {
    _rememberVisited(details);
    setState(() {
      _anime = AnimeWithSources(
        shikimoriAnime: details,
        sources: const [],
        related: const [],
      );
      _loading = false;
      _fullDataLoaded = false;
      _error = null;
    });
  }

  void _applyFull(ShikimoriAnimeDetails details, AnimeWithSources full) {
    _rememberVisited(details);
    final defaultSource = full.defaultSource;
    final library = context.read<LibraryStore>();
    if (defaultSource != null) {
      // Move favourite/status from temporary snapshot to real playable release.
      library.adoptEntry(-details.id, defaultSource.release);
      library.syncSnapshot(defaultSource.release);
    }
    setState(() {
      _anime = full;
      _fullDataLoaded = true;
      _error = null;
    });
  }

  void _rememberVisited(ShikimoriAnimeDetails anime) {
    if (_visitedSaved) return;
    _visitedSaved = true;
    context.read<SearchStore>().addVisited(anime);
  }

  AnimeRelease? get _librarySnapshot {
    final anime = _anime;
    if (anime == null) return null;
    return anime.defaultSource?.release ??
        AnimeRelease.fromShikimoriDetails(anime.shikimoriAnime);
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _playFromSources() {
    final anime = _anime;
    if (anime == null) return;
    context.push(
      '/anime/shikimori/${anime.shikimoriAnime.id}/voices',
      extra: anime,
    );
  }

  void _openRelated(ShikimoriAnime anime) {
    context.push('/anime/shikimori/${anime.id}', extra: anime);
  }

  void _toggleFavorite() {
    final release = _librarySnapshot;
    if (release == null) return;
    context.read<LibraryStore>().toggleFavorite(release);
    // The store updates synchronously; rebuilding the page here makes the
    // heart flip in the same frame even if a provider notification is
    // coalesced with an in-flight refresh.
    setState(() {});
  }

  void _selectStatus(CollectionStatus status) {
    final release = _librarySnapshot;
    if (release == null) return;
    context.read<LibraryStore>().setStatus(release, status);
    setState(() {});
  }

  void _removeStatus() {
    final release = _librarySnapshot;
    if (release == null) return;
    context.read<LibraryStore>().setStatus(release, null);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final anime = _anime;
    return AppPage(
      onBack: _back,
      child: DetailsContent(
        animeId: widget.shikimoriId,
        loading: _loading,
        refreshing: _refreshing,
        error: _error,
        onRefresh: () => _load(refresh: true),
        child: anime == null
            ? null
            : DetailsSections(
                anime: anime,
                librarySnapshot: _librarySnapshot,
                fullDataLoaded: _fullDataLoaded,
                shikimoriId: widget.shikimoriId,
                onPlay: _playFromSources,
                onToggleFavorite: _toggleFavorite,
                onSelectStatus: _selectStatus,
                onRemoveStatus: _removeStatus,
                onOpenRelated: _openRelated,
                onViewAllRelated: () => context.push(
                  '/anime/shikimori/${widget.shikimoriId}/related',
                  extra: RelatedArgs(
                    items: anime.related,
                    title: anime.displayTitle,
                  ),
                ),
              ),
      ),
    );
  }
}
