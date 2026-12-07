import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_skeleton.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:material_ui/material_ui.dart';

SliverGridDelegateWithFixedCrossAxisCount _gridDelegate(
  BuildContext context,
  double width, {
  bool dense = false,
  int maxColumns = 8,
}) {
  final spacing = width < 600 ? 12.0 : 18.0;
  final sizing = Theme.of(context).extension<AppSizingTheme>();
  final densityScale = sizing?.densityScale ?? 1;
  final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final growth = ((width - 600) / 1000).clamp(0.0, 1.0);
  final minWidth =
      (width < 600 ? 136 : (dense ? 156 : 172 + 72 * growth)) *
      (sizing?.cardScale ?? 1) *
      textScale.clamp(1.0, 1.5);
  final itemSpacing = spacing * densityScale;
  final columns = ((width + itemSpacing) / (minWidth + itemSpacing))
      .floor()
      .clamp(1, maxColumns);
  final tileWidth = (width - itemSpacing * (columns - 1)) / columns;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: itemSpacing,
    mainAxisSpacing: (width < 600 ? 20 : 26) * densityScale,
    mainAxisExtent: animeCardExtent(context, tileWidth, dense: dense),
  );
}

class SliverAnimeGrid<T extends Object> extends StatelessWidget {
  const SliverAnimeGrid({
    super.key,
    required this.items,
    required this.onTap,
    this.dense = false,
    this.maxColumns = 8,
    this.maxRows,
  }) : assert(maxRows == null || maxRows > 0);

  final List<T> items;
  final void Function(T anime) onTap;
  final bool dense;
  final int maxColumns;

  /// Limits a preview using the same adaptive columns as the full grid.
  final int? maxRows;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final layout = _gridDelegate(
          context,
          constraints.crossAxisExtent,
          dense: dense,
          maxColumns: maxColumns,
        );
        return SliverGrid(
          gridDelegate: layout,
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final anime = items[index];
              return AnimeCard(
                anime: anime,
                onTap: () => onTap(anime),
                dense: dense,
              );
            },
            childCount: maxRows == null
                ? items.length
                : items.length.clamp(0, maxRows! * layout.crossAxisCount),
          ),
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
    this.rows,
  });

  final int? count;
  final bool dense;
  final int maxColumns;
  final int? rows;

  @override
  Widget build(BuildContext context) {
    return SkeletonRegion.sliver(
      child: SliverLayoutBuilder(
        builder: (context, constraints) {
          final delegate = _gridDelegate(
            context,
            constraints.crossAxisExtent,
            dense: dense,
            maxColumns: maxColumns,
          );
          final rowCount =
              rows ??
              skeletonItemCount(
                constraints.remainingPaintExtent,
                delegate.mainAxisExtent!,
                spacing: delegate.mainAxisSpacing,
              );
          return SliverGrid(
            gridDelegate: delegate,
            delegate: SliverChildBuilderDelegate(
              (context, index) => AnimeCardSkeleton(dense: dense),
              childCount: count ?? rowCount * delegate.crossAxisCount,
            ),
          );
        },
      ),
    );
  }
}
