import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/catalog_refresh_button.dart';
import 'package:anishka/ui/core/widgets/section_header.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:material_ui/material_ui.dart';

/// A short airing selection above the complete catalog, in the same scroll view.
class OngoingSection extends StatelessWidget {
  const OngoingSection({
    super.key,
    required this.items,
    required this.grid,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onSeeAll,
    required this.onOpen,
    required this.refreshing,
    required this.onRefresh,
  });

  final List<ShikimoriAnime> items;
  final bool grid;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onSeeAll;
  final ValueChanged<ShikimoriAnime> onOpen;
  final bool refreshing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final stacked = constraints.maxWidth < 420 * scale;
              final seeAll = Tooltip(
                key: const ValueKey('ongoing-see-all'),
                message: 'смотреть все',
                child: Material(
                  color: AppColors.surface.withValues(alpha: 0.8),
                  shape: CircleBorder(
                    side: BorderSide(color: AppColors.border),
                  ),
                  child: AppInkWell(
                    label: 'смотреть все',
                    customBorder: const CircleBorder(),
                    onTap: onSeeAll,
                    child: const SizedBox.square(
                      dimension: 48,
                      child: AppIcon(AppIcons.arrowRight, size: 18),
                    ),
                  ),
                ),
              );
              final actions = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  seeAll,
                  CatalogRefreshButton(
                    key: const ValueKey('ongoing-refresh'),
                    busy: loading || refreshing,
                    onRefresh: onRefresh,
                    tooltip: 'обновить онгоинги',
                  ),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: 'онгоинги',
                    subtitle: 'выходят сейчас',
                    compact: constraints.maxWidth < 760,
                    trailing: stacked ? null : actions,
                  ),
                  if (stacked) ...[const SizedBox(height: 12), actions],
                ],
              );
            },
          ),
        ),
      ),
      if (items.isEmpty && loading)
        if (grid)
          const SliverAnimeGridSkeleton(rows: 3)
        else
          const SliverAnimeListSkeleton(count: 4)
      else if (items.isEmpty && error != null)
        SliverToBoxAdapter(
          child: ErrorState(message: error!, onRetry: onRetry, compact: true),
        )
      else if (items.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'сейчас нет выходящих аниме',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 13,
                color: AppColors.textMuted,
              ),
            ),
          ),
        )
      else if (grid)
        SliverAnimeGrid(items: items, onTap: onOpen, maxRows: 3)
      else
        SliverAnimeList(items: items.take(4).toList(), onTap: onOpen),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 22),
          child: Divider(height: 1, color: AppColors.border),
        ),
      ),
    ],
  );
}
