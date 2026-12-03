import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/section_header.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/home/widgets/ongoing_skeleton.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

/// Ongoing catalog presentation; loading and pagination stay in OngoingView.
class OngoingCatalog extends StatelessWidget {
  const OngoingCatalog({
    super.key,
    required this.items,
    required this.grid,
    required this.loading,
    required this.loadingMore,
    required this.refreshing,
    required this.error,
    required this.scrollController,
    required this.onRetry,
    required this.onRefresh,
    required this.onOpen,
  });

  final List<ShikimoriAnime> items;
  final bool grid;
  final bool loading;
  final bool loadingMore;
  final bool refreshing;
  final String? error;
  final ScrollController scrollController;
  final VoidCallback onRetry;
  final RefreshCallback onRefresh;
  final ValueChanged<ShikimoriAnime> onOpen;

  @override
  Widget build(BuildContext context) {
    if (loading && items.isEmpty) {
      return OngoingSkeleton(grid: grid);
    }
    if (error != null && items.isEmpty) {
      return Center(
        child: ErrorState(message: error!, onRetry: onRetry),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: EmptyState(
          icon: AppIcons.playCircle,
          title: 'в эфире пока тихо',
          message: 'онгоинги появятся здесь, как только их добавят в каталог.',
          actionLabel: 'обновить',
          onAction: onRefresh,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return RefreshIndicator(
          onRefresh: onRefresh,
          color: AppColors.accentBright,
          backgroundColor: AppColors.surfaceHigh,
          displacement: 20,
          child: CustomScrollView(
            key: PageStorageKey('ongoing-${grid ? 'grid' : 'list'}'),
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 18),
                  child: SectionHeader(
                    title: 'сейчас в эфире',
                    subtitle:
                        '${releasesLabel(items.length)} · данные с shikimori',
                    compact: compact,
                    trailing: _RefreshButton(
                      busy: refreshing,
                      onTap: onRefresh,
                    ),
                  ),
                ),
              ),
              if (grid)
                SliverAnimeGrid(items: items, onTap: onOpen)
              else
                SliverAnimeList(items: items, onTap: onOpen),
              if (loadingMore)
                SliverPadding(
                  padding: const EdgeInsets.only(top: 18),
                  sliver: grid
                      ? const SliverAnimeGridSkeleton()
                      : const SliverAnimeListSkeleton(),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          ),
        );
      },
    );
  }
}

class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'обновить',
      child: Material(
        color: AppColors.surface.withValues(alpha: 0.8),
        shape: CircleBorder(side: BorderSide(color: AppColors.border)),
        child: AppInkWell(
          label: 'обновить',
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const AppIcon(AppIcons.arrowClockwise, size: 18),
          ),
        ),
      ),
    );
  }
}
