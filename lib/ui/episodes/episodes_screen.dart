import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/episodes/view_models/episodes_view_model.dart';
import 'package:anishka/ui/episodes/widgets/episode_catalog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Episode selection; playback starts immediately after choosing an episode.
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
  late EpisodesViewModel _model;

  @override
  void initState() {
    super.initState();
    _createModel();
  }

  void _createModel() {
    _model = EpisodesViewModel(
      repository: context.read<AppServices>().repository,
      library: context.read<LibraryStore>(),
      voiceId: widget.voiceId,
      animeId: widget.shikimoriId,
      anime: widget.animeWithSources,
    );
    if (_model.anime == null) _model.load();
  }

  @override
  void didUpdateWidget(covariant EpisodesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shikimoriId == widget.shikimoriId &&
        oldWidget.voiceId == widget.voiceId &&
        oldWidget.animeWithSources == widget.animeWithSources) {
      return;
    }
    _model.dispose();
    _createModel();
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _play(AnimeEpisode episode) {
    final source = _model.source;
    if (source == null) return;
    _model.rememberEpisode(episode);
    context.push(
      '/watch/${source.release.id}/${episode.ordinal}'
      '?voice=${Uri.encodeComponent(source.voiceover.id)}',
      extra: source,
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) {
        final source = _model.source;
        final anime = _model.anime;
        final progress = source == null
            ? null
            : library.progressFor(source.shikimoriAnime.id);
        return DiscordActivityScope(
          activity: anime == null
              ? null
              : DiscordActivity.anime(
                  title: anime.displayTitle,
                  posterUrl: anime.posterUrl,
                  action: DiscordAnimeAction.episodes,
                ),
          child: AppPage(
            onBack: _back,
            child: EpisodeCatalog(
              title: _model.anime?.displayTitle,
              voice: source?.voiceover,
              episodes: _model.episodes,
              currentEpisode: source == null
                  ? null
                  : progress?.continuationIn(source.episodes),
              watchedEpisodes: progress?.watchedEpisodes ?? const {},
              loading: _model.loading,
              error: _model.error,
              animeId: widget.shikimoriId,
              voiceId: widget.voiceId,
              initialEpisodeOrdinal: widget.initialEpisodeOrdinal,
              onRetry: _model.load,
              onPlay: source == null ? null : _play,
            ),
          ),
        );
      },
    );
  }
}
