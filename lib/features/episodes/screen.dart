import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_episode.dart';
import '../../core/models/anime_source.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/library_store.dart';
import '../../core/utils/errors.dart';
import '../../ui/widgets/app_page.dart';
import 'widgets/catalog.dart';

/// Second step of playback: episodes of the selected voiceover.
///
/// Tapping an episode opens the player immediately — there is no extra
/// "смотреть серию" button.
class EpisodesScreen extends StatefulWidget {
  const EpisodesScreen({
    super.key,
    required this.voiceId,
    this.animeWithSources,
    this.shikimoriId,
    this.initialEpisodeOrdinal,
  });

  final String voiceId;
  final AnimeWithSources? animeWithSources;
  final int? shikimoriId;
  final int? initialEpisodeOrdinal;

  @override
  State<EpisodesScreen> createState() => _EpisodesScreenState();
}

class _EpisodesScreenState extends State<EpisodesScreen> {
  late final UnifiedRepository _repository;
  AnimeWithSources? _anime;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = context.read<AppServices>().repository;
    _anime = widget.animeWithSources;
    if (_anime == null) _load();
  }

  @override
  void didUpdateWidget(covariant EpisodesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animeWithSources != widget.animeWithSources &&
        widget.animeWithSources != null) {
      _anime = widget.animeWithSources;
    }
  }

  int? get _animeId => widget.shikimoriId ?? _anime?.shikimoriAnime.id;

  Future<void> _load() async {
    final id = _animeId;
    if (id == null || id <= 0) {
      setState(() => _error = 'не удалось определить аниме.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final anime = await _repository.getAnimeWithSources(id);
      if (!mounted) return;
      setState(() {
        _anime = anime;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _play(AnimeSource source, AnimeEpisode episode) {
    final voice = source.voiceover;
    final library = context.read<LibraryStore>();
    library.saveProgress(
      releaseId: source.release.id,
      episode: episode.ordinal,
      voice: voice.id,
    );
    context.push(
      '/watch/${source.release.id}/${episode.ordinal}'
      '?voice=${Uri.encodeComponent(voice.id)}',
      extra: source,
    );
  }

  AnimeSource? _sourceFor(AnimeWithSources anime) {
    for (final source in anime.sources) {
      if (source.voiceover.id == widget.voiceId) return source;
    }
    // GoRouter may double-encode some ids; try a decoded variant as a fallback.
    final decoded = Uri.decodeComponent(widget.voiceId);
    for (final source in anime.sources) {
      if (source.voiceover.id == decoded) return source;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final anime = _anime;
    final library = context.watch<LibraryStore>();
    final source = anime == null ? null : _sourceFor(anime);
    final episodes = source?.episodes.toList() ?? <AnimeEpisode>[];
    episodes.sort((a, b) => a.ordinal.compareTo(b.ordinal));
    final progress = source == null
        ? null
        : library.progressFor(source.release.id);

    return AppPage(
      onBack: _back,
      child: EpisodeCatalog(
        title: anime?.displayTitle,
        voice: source?.voiceover,
        episodes: episodes,
        currentEpisode: progress?.episode,
        loading: _loading,
        error: _error,
        animeId: widget.shikimoriId,
        voiceId: widget.voiceId,
        initialEpisodeOrdinal: widget.initialEpisodeOrdinal,
        onRetry: _load,
        onPlay: source == null ? null : (episode) => _play(source, episode),
      ),
    );
  }
}
