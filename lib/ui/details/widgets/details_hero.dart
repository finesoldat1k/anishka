import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/details/widgets/details_actions.dart';
import 'package:anishka/ui/details/widgets/details_artwork.dart';
import 'package:anishka/ui/details/widgets/details_heading.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Details header that grows with its title, actions and accessibility text.
class DetailsHero extends StatelessWidget {
  const DetailsHero({
    super.key,
    required this.anime,
    required this.librarySnapshot,
    required this.compact,
    required this.onPlay,
    this.resuming = false,
    required this.onToggleFavorite,
    required this.onSelectStatus,
    required this.onRemoveStatus,
  });

  final AnimeWithSources anime;
  final AnimeRelease? librarySnapshot;
  final bool compact;
  final VoidCallback onPlay;
  final bool resuming;
  final VoidCallback onToggleFavorite;
  final ValueChanged<CollectionStatus> onSelectStatus;
  final VoidCallback onRemoveStatus;

  AnimeRelease? get _primaryRelease =>
      librarySnapshot ?? anime.defaultSource?.release;

  bool get _hasEpisodes {
    if (anime.sources.isNotEmpty) return anime.hasEpisodes;
    // Sources are still loading. Keep play enabled for everything that is
    // not an announced title; the voices page will finish loading them.
    return anime.shikimoriAnime.status != 'anons';
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    final primaryRelease = _primaryRelease;
    final status = primaryRelease != null
        ? library.statusOf(primaryRelease.libraryId)
        : null;
    final favorite = primaryRelease != null
        ? library.isFavorite(primaryRelease.libraryId)
        : false;
    final progress = library.progressFor(anime.shikimoriAnime.id);

    final details = anime.shikimoriAnime;
    final poster = details.posterOriginalUrl ?? details.posterUrl;
    final background = details.backgroundUrl ?? details.metadataBackground;
    final hasEpisodes = _hasEpisodes;
    final note = !hasEpisodes
        ? 'серии ещё не вышли — загляните позже'
        : progress != null
        ? progress.watchedEpisodes.contains(progress.episode) &&
                  progress.positionSeconds == 0
              ? 'просмотрена серия ${progress.episode}'
              : 'вы остановились на серии ${progress.episode}'
        : null;
    final actions = DetailsActions(
      compact: compact,
      hasEpisodes: hasEpisodes,
      favorite: favorite,
      status: status,
      note: note,
      onPlay: onPlay,
      resuming: resuming,
      onToggleFavorite: onToggleFavorite,
      onSelectStatus: onSelectStatus,
      onRemoveStatus: onRemoveStatus,
    );
    final padding = pagePadding(MediaQuery.sizeOf(context).width);

    return Stack(
      children: [
        Positioned.fill(
          child: DetailsBackdrop(background: background, poster: poster),
        ),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 1280,
              minHeight: compact ? 0 : 480,
            ),
            child: Padding(
              padding: pageInsets(
                context,
                horizontal: padding,
                top: MediaQuery.paddingOf(context).top + (compact ? 78 : 104),
                bottom: compact ? 32 : 48,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DetailsPoster(
                        url: poster,
                        title: details.displayTitle,
                        width: compact ? 96 : 196,
                      ),
                      SizedBox(width: compact ? 16 : 28),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(top: compact ? 2 : 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              DetailsHeading(
                                details: details,
                                compact: compact,
                              ),
                              if (!compact) ...[
                                const SizedBox(height: 24),
                                actions,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (compact) ...[const SizedBox(height: 22), actions],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
