import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/anime_info.dart';
import 'package:anishka/ui/core/widgets/anime_layout.dart';
import 'package:anishka/ui/core/widgets/anime_skeleton.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Compact, scannable list rendering of anime entries.
class SliverAnimeList<T extends Object> extends StatelessWidget {
  const SliverAnimeList({super.key, required this.items, required this.onTap});

  final List<T> items;
  final void Function(T anime) onTap;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final metrics = AnimeListMetrics.forContext(
          context,
          constraints.crossAxisExtent,
        );
        // Keep each gap with its row so an offscreen section does not estimate
        // separator children as full-height tiles before it enters the viewport.
        return SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, index) {
            final anime = items[index];
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == items.length - 1 ? 0 : metrics.spacing,
              ),
              child: AnimeListTile(anime: anime, onTap: () => onTap(anime)),
            );
          },
        );
      },
    );
  }
}

class AnimeListTile extends StatefulWidget {
  const AnimeListTile({super.key, required this.anime, required this.onTap});

  final Object anime;
  final VoidCallback onTap;

  @override
  State<AnimeListTile> createState() => _AnimeListTileState();
}

class _AnimeListTileState extends State<AnimeListTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryStore>();
    final adapter = AnimeCardAdapter(widget.anime);
    final libraryId = adapter.libraryId;
    final status = libraryId != null ? library.statusOf(libraryId) : null;
    final favorite = libraryId != null && library.isFavorite(libraryId);
    final progress =
        library.progressFor(adapter.id) ??
        (libraryId != null ? library.progressFor(libraryId) : null);

    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = AnimeListMetrics.forContext(
          context,
          constraints.maxWidth,
        );
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: metrics.extent(context)),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: _hovered
                    ? AppColors.surfaceHigh.withValues(alpha: 0.9)
                    : AppColors.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hovered
                      ? AppColors.accent.withValues(alpha: 0.42)
                      : AppColors.border,
                ),
                boxShadow: _hovered
                    ? [
                        BoxShadow(
                          color: AppColors.accent.withValues(alpha: 0.10),
                          blurRadius: 22,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: Material(
                color: Colors.transparent,
                child: AppInkWell(
                  onTap: widget.onTap,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: EdgeInsets.all(metrics.padding),
                    child: Row(
                      children: [
                        SizedBox(
                          width: metrics.posterWidth,
                          child: AspectRatio(
                            aspectRatio: 2 / 3,
                            child: AppImage(
                              url: adapter.posterUrl,
                              borderRadius: BorderRadius.circular(10),
                              memCacheWidth: (metrics.posterWidth * 3).ceil(),
                            ),
                          ),
                        ),
                        SizedBox(width: metrics.gap),
                        Expanded(
                          child: AnimeListInfo(
                            anime: adapter,
                            metrics: metrics,
                            favorite: favorite,
                            status: status,
                            episode: progress?.episode,
                          ),
                        ),
                        const SizedBox(width: 10),
                        AppIcon(
                          AppIcons.caretRight,
                          size: metrics.iconSize,
                          color: _hovered
                              ? AppColors.accentBright
                              : AppColors.textFaint,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SliverAnimeListSkeleton extends StatelessWidget {
  const SliverAnimeListSkeleton({super.key, this.count});

  final int? count;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final metrics = AnimeListMetrics.forContext(
          context,
          constraints.crossAxisExtent,
        );
        return SliverSkeletonList(
          count: count,
          itemExtent: metrics.extent(context),
          spacing: metrics.spacing,
          itemBuilder: (context, index) => const AnimeListTileSkeleton(),
        );
      },
    );
  }
}
