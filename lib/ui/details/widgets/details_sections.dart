import 'package:anishka/data/models/anime_release.dart';
import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/widgets/source_note.dart';
import 'package:anishka/ui/details/widgets/details_body.dart';
import 'package:anishka/ui/details/widgets/details_hero.dart';
import 'package:anishka/ui/details/widgets/related_releases.dart';
import 'package:anishka/ui/details/widgets/trailer_section.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

/// The ordered content sections that make up an anime details page.
class DetailsSections extends StatelessWidget {
  const DetailsSections({
    super.key,
    required this.anime,
    required this.librarySnapshot,
    required this.loadingDetails,
    required this.shikimoriId,
    required this.onPlay,
    required this.resuming,
    required this.onToggleFavorite,
    required this.onSelectStatus,
    required this.onRemoveStatus,
    required this.onOpenRelated,
    required this.onViewAllRelated,
  });

  final AnimeWithSources anime;
  final AnimeRelease? librarySnapshot;
  final bool loadingDetails;
  final int shikimoriId;
  final VoidCallback onPlay;
  final bool resuming;
  final VoidCallback onToggleFavorite;
  final ValueChanged<CollectionStatus> onSelectStatus;
  final VoidCallback onRemoveStatus;
  final ValueChanged<ShikimoriAnime> onOpenRelated;
  final VoidCallback onViewAllRelated;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final padding = pagePadding(width);
    final compact = width < 760;
    final trailerId = anime.shikimoriAnime.trailerYoutubeId;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: DetailsHero(
            anime: anime,
            librarySnapshot: librarySnapshot,
            compact: compact,
            onPlay: onPlay,
            resuming: resuming,
            onToggleFavorite: onToggleFavorite,
            onSelectStatus: onSelectStatus,
            onRemoveStatus: onRemoveStatus,
          ),
        ),
        SliverToBoxAdapter(
          child: _SectionFrame(
            padding: pageInsets(context, horizontal: padding, top: 28),
            child: DetailsBody(
              anime: anime,
              compact: compact,
              loadingStills: loadingDetails,
            ),
          ),
        ),
        if (anime.related.isNotEmpty || loadingDetails)
          SliverToBoxAdapter(
            child: _SectionFrame(
              padding: pageInsets(context, horizontal: padding, top: 24),
              child: RelatedReleases(
                items: anime.related,
                onOpen: onOpenRelated,
                onViewAll: onViewAllRelated,
                compact: compact,
                shikimoriId: shikimoriId,
                title: anime.displayTitle,
                loading: loadingDetails,
              ),
            ),
          ),
        if (trailerId?.isNotEmpty == true)
          SliverToBoxAdapter(
            child: _SectionFrame(
              padding: pageInsets(context, horizontal: padding, top: 16),
              child: TrailerSection(
                trailerYoutubeId: trailerId,
                trailerThumbnail: anime.shikimoriAnime.trailerThumbnail,
                trailerTitle: anime.displayTitle,
                compact: compact,
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: _SectionFrame(
            padding: pageInsets(context, horizontal: padding),
            child: const SourceNote(),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }
}

class _SectionFrame extends StatelessWidget {
  const _SectionFrame({required this.padding, required this.child});

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1280),
      child: Padding(padding: padding, child: child),
    ),
  );
}
