import 'package:material_ui/material_ui.dart';

import '../../../core/models/anime_episode.dart';
import '../../../core/utils/layout.dart';
import '../../../ui/widgets/episode_card.dart';

class EpisodeList extends StatelessWidget {
  const EpisodeList({
    super.key,
    required this.episodes,
    required this.currentEpisode,
    required this.onPlay,
  });

  final List<AnimeEpisode> episodes;
  final int? currentEpisode;
  final ValueChanged<AnimeEpisode>? onPlay;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final gutter = pageGutter(width, maxWidth: 980);

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, 22, gutter, 0),
      sliver: SliverList.separated(
        itemCount: episodes.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final episode = episodes[index];
          return EpisodeCard(
            episode: episode,
            current: currentEpisode == episode.ordinal,
            currentLabel: 'продолжить',
            compact: compact,
            onTap: episode.hasStream && onPlay != null
                ? () => onPlay!(episode)
                : null,
          );
        },
      ),
    );
  }
}
