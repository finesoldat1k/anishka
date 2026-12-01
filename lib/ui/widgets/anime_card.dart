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

/// Keep poster proportions and reserve room for two lines at the user's scale.
double animeCardExtent(
  BuildContext context,
  double width, {
  bool dense = false,
}) {
  return AnimeCardMetrics(width, dense: dense).extent(context, width);
}

SliverGridDelegateWithFixedCrossAxisCount _gridDelegate(
  BuildContext context,
  double width, {
  bool dense = false,
  int maxColumns = 8,
}) {
  final spacing = width < 600 ? 12.0 : 18.0;
  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final growth = ((width - 600) / 1000).clamp(0.0, 1.0);
  final minWidth =
      (width < 600 ? 136 : (dense ? 156 : 172 + 72 * growth)) *
      textScale.clamp(1.0, 1.5);
  final columns = ((width + spacing) / (minWidth + spacing)).floor().clamp(
    1,
    maxColumns,
  );
  final tileWidth = (width - spacing * (columns - 1)) / columns;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: spacing,
    mainAxisSpacing: width < 600 ? 20 : 26,
    mainAxisExtent: animeCardExtent(context, tileWidth, dense: dense),
  );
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
        final metrics = AnimeCardMetrics(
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
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 190),
                        curve: Curves.easeOut,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _hovered
                                ? AppColors.accent.withValues(alpha: 0.55)
                                : AppColors.border,
                          ),
                          boxShadow: _hovered
                              ? [
                                  BoxShadow(
                                    color: AppColors.accent.withValues(
                                      alpha: 0.18,
                                    ),
                                    blurRadius: 30,
                                    spreadRadius: 2,
                                    offset: const Offset(0, 12),
                                  ),
                                ]
                              : null,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              AnimatedScale(
                                scale: _hovered ? 1.045 : 1,
                                duration: const Duration(milliseconds: 420),
                                curve: Curves.easeOutCubic,
                                child: AppImage(
                                  url: adapter.posterUrl,
                                  memCacheWidth: 520,
                                ),
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x1A000000),
                                      Color(0x00000000),
                                      Color(0x99000000),
                                    ],
                                    stops: [0, 0.55, 1],
                                  ),
                                ),
                              ),
                              if (_hovered) const Center(child: _HoverPlay()),
                              if (pillLabel != null)
                                Positioned(
                                  left: 8,
                                  right: favorite ? 42 : 8,
                                  top: 8,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: _GlassPill(
                                      label: pillLabel,
                                      accent: !isOngoingPill && status == null,
                                      muted: false,
                                      ongoing: isOngoingPill,
                                    ),
                                  ),
                                ),
                              if (favorite)
                                const Positioned(
                                  right: 8,
                                  top: 8,
                                  child: _FavoriteMark(),
                                ),
                              if (adapter.ageRating != null)
                                Positioned(
                                  left: 8,
                                  bottom: 8,
                                  child: _GlassPill(
                                    label: adapter.ageRating!,
                                    muted: true,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: metrics.gap),
                    SizedBox(
                      height: metrics.titleHeight(context),
                      child: Text(
                        adapter.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w500,
                          fontSize: metrics.titleSize,
                          height: 1.25,
                          letterSpacing: -0.2,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: metrics.metaHeight(context),
                      child: Row(
                        children: [
                          if (adapter.score != null) ...[
                            Icon(
                              AppIcons.star,
                              size: metrics.metaSize + 1,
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
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              [
                                if (adapter.year != null) '${adapter.year}',
                                if (adapter.episodeCount != null)
                                  '${adapter.episodeCount} сер.',
                                if (adapter.score == null &&
                                    adapter.year == null)
                                  adapter.statusLabel,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.body,
                                fontSize: metrics.metaSize,
                                fontWeight: FontWeight.w400,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _HoverPlay extends StatelessWidget {
  const _HoverPlay();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.accentGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.55),
            blurRadius: 22,
            spreadRadius: 2,
          ),
        ],
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: const Icon(AppIcons.play, color: Colors.white, size: 26),
    );
  }
}

class _FavoriteMark extends StatelessWidget {
  const _FavoriteMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.72),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: const Icon(
        AppIcons.heart,
        size: 14,
        color: AppColors.accentBright,
      ),
    );
  }
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.label,
    this.accent = false,
    this.muted = false,
    this.ongoing = false,
  });

  final String label;
  final bool accent;
  final bool muted;
  final bool ongoing;

  @override
  Widget build(BuildContext context) {
    Color backgroundColor;
    Color borderColor;
    Color textColor;

    if (ongoing) {
      backgroundColor = AppColors.background.withValues(alpha: 0.85);
      borderColor = Colors.white.withValues(alpha: 0.18);
      textColor = Colors.white;
    } else if (accent) {
      backgroundColor = AppColors.planned.withValues(alpha: 0.92);
      borderColor = Colors.white.withValues(alpha: 0.22);
      textColor = Colors.white;
    } else {
      backgroundColor = AppColors.background.withValues(alpha: 0.70);
      borderColor = Colors.white.withValues(alpha: 0.12);
      textColor = muted ? AppColors.textSoft : Colors.white;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontWeight: FontWeight.w600,
          fontSize: 9.5,
          height: 1.1,
          color: textColor,
        ),
      ),
    );
  }
}

class SliverAnimeGrid<T extends Object> extends StatelessWidget {
  const SliverAnimeGrid({
    super.key,
    required this.items,
    required this.onTap,
    this.dense = false,
    this.maxColumns = 8,
  });

  final List<T> items;
  final void Function(T anime) onTap;
  final bool dense;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        return SliverGrid(
          gridDelegate: _gridDelegate(
            context,
            constraints.crossAxisExtent,
            dense: dense,
            maxColumns: maxColumns,
          ),
          delegate: SliverChildBuilderDelegate((context, index) {
            final anime = items[index];
            return AnimeCard(
              anime: anime,
              onTap: () => onTap(anime),
              dense: dense,
            );
          }, childCount: items.length),
        );
      },
    );
  }
}

class SliverAnimeGridSkeleton extends StatelessWidget {
  const SliverAnimeGridSkeleton({
    super.key,
    this.count,
    this.dense = false,
    this.maxColumns = 8,
  });

  final int? count;
  final bool dense;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return SkeletonRegion(
      child: SliverLayoutBuilder(
        builder: (context, constraints) {
          final delegate = _gridDelegate(
            context,
            constraints.crossAxisExtent,
            dense: dense,
            maxColumns: maxColumns,
          );
          final rows = skeletonItemCount(
            constraints.remainingPaintExtent,
            delegate.mainAxisExtent!,
            spacing: delegate.mainAxisSpacing,
          );
          return SliverGrid(
            gridDelegate: delegate,
            delegate: SliverChildBuilderDelegate(
              (context, index) => AnimeCardSkeleton(dense: dense),
              childCount: count ?? rows * delegate.crossAxisCount,
            ),
          );
        },
      ),
    );
  }
}
