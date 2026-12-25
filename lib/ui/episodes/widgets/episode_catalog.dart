import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/episode_card.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/source_note.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/episodes/widgets/episode_header.dart';
import 'package:anishka/ui/episodes/widgets/episode_list.dart';
import 'package:anishka/ui/episodes/widgets/episodes_skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

/// The episode page's scrollable presentation, independent of route state.
class EpisodeCatalog extends StatefulWidget {
  const EpisodeCatalog({
    super.key,
    required this.title,
    required this.voice,
    required this.episodes,
    required this.currentEpisode,
    this.watchedEpisodes = const {},
    required this.loading,
    required this.error,
    required this.animeId,
    required this.voiceId,
    this.initialEpisodeOrdinal,
    required this.onRetry,
    required this.onPlay,
  });

  final String? title;
  final VoiceoverInfo? voice;
  final List<AnimeEpisode> episodes;
  final int? currentEpisode;
  final Set<int> watchedEpisodes;
  final bool loading;
  final String? error;
  final int? animeId;
  final String voiceId;
  final int? initialEpisodeOrdinal;
  final VoidCallback onRetry;
  final ValueChanged<AnimeEpisode>? onPlay;

  @override
  State<EpisodeCatalog> createState() => _EpisodeCatalogState();
}

class _EpisodeCatalogState extends State<EpisodeCatalog> {
  final _scrollController = AppWheelScrollController();
  final _headerKey = GlobalKey();
  int? _episodeToReveal;

  @override
  void initState() {
    super.initState();
    _episodeToReveal = widget.initialEpisodeOrdinal;
  }

  @override
  void didUpdateWidget(covariant EpisodeCatalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialEpisodeOrdinal != widget.initialEpisodeOrdinal) {
      _episodeToReveal = widget.initialEpisodeOrdinal;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _revealEpisode({required bool compact}) {
    final ordinal = _episodeToReveal;
    if (ordinal == null || widget.episodes.isEmpty) return;
    final index = widget.episodes.indexWhere(
      (episode) => episode.ordinal == ordinal,
    );
    if (index < 0) return;
    _episodeToReveal = null;

    final cardExtent = episodeCardExtent(context, compact: compact);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final headerHeight = _headerKey.currentContext?.size?.height;
      if (headerHeight == null) return;
      final position = _scrollController.position;
      final offset =
          headerHeight +
          22 +
          index * (cardExtent + 8) -
          (position.viewportDimension - cardExtent) / 2;
      _scrollController.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    _revealEpisode(compact: compact);

    return SkeletonRegion(
      child: SafeArea(
        bottom: false,
        child: AppWheelScroll(
          child: CustomScrollView(
            key: PageStorageKey('episodes-${widget.animeId}-${widget.voiceId}'),
            controller: _scrollController,
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Center(
                  key: _headerKey,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: EpisodeHeader(
                      title: widget.title,
                      voice: widget.voice,
                      episodes: widget.episodes,
                      loading: widget.loading && widget.title == null,
                      compact: compact,
                    ),
                  ),
                ),
              ),
              if (widget.error != null)
                SliverToBoxAdapter(
                  child: ErrorState(
                    message: widget.error!,
                    compact: true,
                    onRetry: widget.onRetry,
                  ),
                )
              else if (widget.loading && widget.title == null)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    pageGutter(width, maxWidth: 980),
                    22,
                    pageGutter(width, maxWidth: 980),
                    0,
                  ),
                  sliver: SliverSkeletonList(
                    itemExtent: episodeCardExtent(context, compact: compact),
                    spacing: 8,
                    itemBuilder: (context, index) =>
                        const EpisodeCardSkeleton(),
                  ),
                )
              else if (widget.voice == null)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: AppIcons.waveform,
                    title: 'озвучка не найдена',
                    message:
                        'эта студия больше не отдаёт серии для этого тайтла. '
                        'вернитесь и выберите другую озвучку.',
                    compact: true,
                  ),
                )
              else if (widget.episodes.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: AppIcons.filmStrip,
                    title: 'серий пока нет',
                    message: 'у этой озвучки ещё нет доступных серий.',
                    compact: true,
                  ),
                )
              else
                EpisodeList(
                  episodes: widget.episodes,
                  currentEpisode: widget.currentEpisode,
                  watchedEpisodes: widget.watchedEpisodes,
                  onPlay: widget.onPlay,
                ),
              SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: SourceNote(
                        padding: EdgeInsets.only(top: 28, bottom: 30),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
