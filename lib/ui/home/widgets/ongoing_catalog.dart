import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/catalog_refresh_button.dart';
import 'package:anishka/ui/core/widgets/section_header.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

/// Catalog presentation; loading and pagination stay in OngoingView.
class OngoingCatalog extends StatelessWidget {
  const OngoingCatalog({
    super.key,
    required this.items,
    required this.grid,
    required this.loading,
    required this.loadingMore,
    required this.refreshing,
    required this.error,
    required this.loadMoreError,
    required this.scrollController,
    required this.onRetry,
    required this.onLoadMoreRetry,
    required this.onRefresh,
    required this.onOpen,
    this.ongoingOnly = false,
    this.ongoingSection,
    this.query = '',
    this.onClearSearch,
  });

  final List<ShikimoriAnime> items;
  final bool grid;
  final bool loading;
  final bool loadingMore;
  final bool refreshing;
  final String? error;
  final String? loadMoreError;
  final ScrollController scrollController;
  final VoidCallback onRetry;
  final VoidCallback onLoadMoreRetry;
  final RefreshCallback onRefresh;
  final ValueChanged<ShikimoriAnime> onOpen;
  final bool ongoingOnly;
  final Widget? ongoingSection;
  final String query;
  final VoidCallback? onClearSearch;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        return RefreshIndicator(
          onRefresh: onRefresh,
          color: AppColors.accentBright,
          backgroundColor: AppColors.surfaceHigh,
          displacement: 20,
          child: CustomScrollView(
            key: PageStorageKey(
              '${ongoingOnly ? 'ongoing' : 'catalog'}-${grid ? 'grid' : 'list'}',
            ),
            controller: scrollController,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              ?ongoingSection,
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 18),
                  child: SectionHeader(
                    title: ongoingOnly ? 'онгоинги' : 'каталог аниме',
                    subtitle: ongoingOnly
                        ? query.isEmpty
                              ? 'все аниме, которые выходят сейчас'
                              : loading
                              ? 'ищем «$query»'
                              : '${releasesLabel(items.length)} по запросу «$query»'
                        : items.isEmpty
                        ? 'все аниме · по популярности'
                        : '${releasesLabel(items.length)} · по популярности',
                    compact: compact,
                    trailing: CatalogRefreshButton(
                      busy: refreshing,
                      onRefresh: onRefresh,
                    ),
                  ),
                ),
              ),
              if (items.isEmpty && loading)
                if (grid)
                  const SliverAnimeGridSkeleton()
                else
                  const SliverAnimeListSkeleton()
              else if (items.isEmpty && error != null)
                SliverToBoxAdapter(
                  child: ErrorState(
                    message: error!,
                    onRetry: onRetry,
                    compact: true,
                  ),
                )
              else if (items.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: query.isNotEmpty
                        ? AppIcons.magnifyingGlass
                        : AppIcons.playCircle,
                    title: query.isNotEmpty
                        ? 'ничего не найдено'
                        : ongoingOnly
                        ? 'пока нет онгоингов'
                        : 'каталог пока пуст',
                    message: query.isNotEmpty
                        ? 'попробуйте другое название или сбросьте поиск, чтобы увидеть все онгоинги.'
                        : ongoingOnly
                        ? 'выходящие аниме появятся здесь, когда станут доступны.'
                        : 'аниме появятся здесь, как только каталог станет доступен.',
                    actionLabel: query.isNotEmpty
                        ? 'сбросить поиск'
                        : 'обновить',
                    onAction: query.isNotEmpty ? onClearSearch : onRefresh,
                    compact: true,
                  ),
                )
              else if (grid)
                SliverAnimeGrid(items: items, onTap: onOpen)
              else
                SliverAnimeList(items: items, onTap: onOpen),
              if (loadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                ),
              if (loadMoreError != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Column(
                      children: [
                        Text(loadMoreError!, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          key: const ValueKey('catalog-load-more-retry'),
                          onPressed: onLoadMoreRetry,
                          icon: const AppIcon(
                            AppIcons.arrowClockwise,
                            size: 16,
                          ),
                          label: const Text('загрузить ещё раз'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          ),
        );
      },
    );
  }
}
