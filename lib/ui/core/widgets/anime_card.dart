import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/widgets/anime_info.dart';
import 'package:anishka/ui/core/widgets/anime_layout.dart';
import 'package:anishka/ui/core/widgets/anime_poster.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Keep poster proportions and reserve room for two lines at the user's scale.
double animeCardExtent(
  BuildContext context,
  double width, {
  bool dense = false,
}) {
  return AnimeCardMetrics.forContext(
    context,
    width,
    dense: dense,
  ).extent(context, width);
}

class AnimeCard extends StatefulWidget {
  const AnimeCard({
    super.key,
    required this.anime,
    required this.onTap,
    this.dense = false,
  });

  final Object anime; // AnimeRelease | ShikimoriAnime | ShikimoriAnimeDetails
  final VoidCallback onTap;
  final bool dense;

  @override
  State<AnimeCard> createState() => _AnimeCardState();
}

class _AnimeCardState extends State<AnimeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    final adapter = AnimeCardAdapter(widget.anime);
    final libraryId = adapter.libraryId;
    final status = libraryId != null ? library.statusOf(libraryId) : null;
    final favorite = libraryId != null ? library.isFavorite(libraryId) : false;
    final progress =
        library.progressFor(adapter.id) ??
        (libraryId != null ? library.progressFor(libraryId) : null);

    final pillLabel = status != null
        ? (status == CollectionStatus.watching && progress != null
              ? '${status.label} · ${progress.episode} серия'
              : status.label)
        : (adapter.isOngoing ? 'онгоинг' : null);
    final isOngoingPill = status == null && adapter.isOngoing;

    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = AnimeCardMetrics.forContext(
          context,
          constraints.maxWidth,
          dense: widget.dense,
        );
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Material(
            color: Colors.transparent,
            child: AppInkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(16),
              child: AnimatedScale(
                scale: _hovered ? 1.02 : 1,
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AnimeCardPoster(
                        url: adapter.posterUrl,
                        hovered: _hovered,
                        pillLabel: pillLabel,
                        ongoing: isOngoingPill,
                        accent: !isOngoingPill && status == null,
                        favorite: favorite,
                        ageRating: adapter.ageRating,
                      ),
                    ),
                    SizedBox(height: metrics.gap),
                    AnimeCardInfo(anime: adapter, metrics: metrics),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
