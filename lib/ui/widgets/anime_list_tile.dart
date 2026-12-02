import 'package:material_ui/material_ui.dart';
import 'package:anishka/ui/icons/app_icons.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_card_item.dart';
import '../../core/storage/library_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import 'app_image.dart';
import 'app_ink_well.dart';
import 'anime_layout.dart';
import 'skeleton.dart';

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
        return SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (context, index) =>
              SizedBox(height: metrics.spacing),
          itemBuilder: (context, index) {
            final anime = items[index];
            return AnimeListTile(anime: anime, onTap: () => onTap(anime));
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

    final meta = <String>[
      if (adapter.year != null) '${adapter.year}',
      if (adapter.episodeCount != null && adapter.episodeCount! > 0)
        '${adapter.episodeCount} сер.',
      if (adapter.statusLabel.isNotEmpty) adapter.statusLabel,
    ];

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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                adapter.displayTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppFonts.display,
                                  fontWeight: FontWeight.w500,
                                  fontSize: metrics.titleSize,
                                  height: 1.2,
                                  letterSpacing: -0.25,
                                  color: AppColors.text,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  if (adapter.score != null &&
                                      adapter.score! > 0) ...[
                                    AppIcon(
                                      AppIcons.star,
                                      size: metrics.metaSize + 2,
                                      color: AppColors.gold,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      formatScore(adapter.score),
                                      style: TextStyle(
                                        fontFamily: AppFonts.body,
                                        fontSize: metrics.metaSize,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSoft,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                  ],
                                  Expanded(
                                    child: Text(
                                      meta.join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AppFonts.body,
                                        fontSize: metrics.metaSize,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                  if (favorite)
                                    const Padding(
                                      padding: EdgeInsets.only(left: 8),
                                      child: AppIcon(
                                        AppIcons.heart,
                                        size: 14,
                                        color: AppColors.accentBright,
                                      ),
                                    ),
                                ],
                              ),
                              if (status != null) ...[
                                const SizedBox(height: 8),
                                _StatusPill(
                                  status: status,
                                  episode: progress?.episode,
                                  fontSize: metrics.statusSize,
                                ),
                              ],
                            ],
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.status,
    this.episode,
    required this.fontSize,
  });

  final CollectionStatus status;
  final int? episode;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      CollectionStatus.planned => AppColors.planned,
      CollectionStatus.watching => AppColors.watching,
      CollectionStatus.completed => AppColors.completed,
    };
    final label = status == CollectionStatus.watching && episode != null
        ? '${status.label} · $episode серия'
        : status.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: fontSize,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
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
