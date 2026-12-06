import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/anime_grid.dart';
import 'package:anishka/ui/core/widgets/anime_list_tile.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/search/widgets/search_skeleton.dart';
import 'package:anishka/ui/search/widgets/search_start.dart';
import 'package:material_ui/material_ui.dart';

/// Empty, loading, error and result branches used to compose the search page.
class SearchContent extends StatelessWidget {
  const SearchContent({
    super.key,
    required this.query,
    this.filters = const AnimeSearchFilters(),
    required this.loading,
    required this.error,
    required this.results,
    required this.mode,
    required this.suggestions,
    required this.history,
    required this.visited,
    required this.onSuggestion,
    required this.onHistoryRemove,
    required this.onVisitedTap,
    required this.onClearHistory,
    required this.onClearVisited,
    required this.onRetry,
    required this.onClear,
    required this.onOpen,
  });

  final String query;
  final AnimeSearchFilters filters;
  final bool loading;
  final String? error;
  final List<ShikimoriAnime> results;
  final AnimeViewMode mode;
  final List<String> suggestions;
  final List<String> history;
  final List<VisitedAnime> visited;
  final ValueChanged<String> onSuggestion;
  final ValueChanged<String> onHistoryRemove;
  final ValueChanged<VisitedAnime> onVisitedTap;
  final VoidCallback? onClearHistory;
  final VoidCallback? onClearVisited;
  final VoidCallback onRetry;
  final VoidCallback onClear;
  final ValueChanged<ShikimoriAnime> onOpen;

  @override
  Widget build(BuildContext context) {
    if (query.isEmpty && filters.isEmpty) {
      return SearchStart(
        key: const ValueKey('start'),
        suggestions: suggestions,
        history: history,
        visited: visited,
        onSuggestion: onSuggestion,
        onHistoryTap: onSuggestion,
        onHistoryRemove: onHistoryRemove,
        onVisitedTap: onVisitedTap,
        onClearHistory: onClearHistory,
        onClearVisited: onClearVisited,
      );
    }
    if (error != null) {
      return ErrorState(
        key: const ValueKey('error'),
        message: error!,
        onRetry: onRetry,
      );
    }
    if (loading) {
      return mode == AnimeViewMode.grid
          ? const SearchGridSkeleton(key: ValueKey('loading-grid'))
          : const SearchListSkeleton(key: ValueKey('loading-list'));
    }
    if (results.isEmpty) {
      return EmptyState(
        key: const ValueKey('empty'),
        icon: AppIcons.magnifyingGlassMinus,
        title: 'ничего не нашлось',
        message: filters.isEmpty
            ? 'попробуйте другое название или проверьте раскладку.'
            : 'попробуйте другое название или измените фильтры.',
        actionLabel: 'сбросить поиск',
        onAction: onClear,
      );
    }

    final resultsId = 'results-$query-${filters.cacheKey}-${mode.name}';
    return AppWheelScroll(
      // The switcher keeps both result panes mounted during a transition.
      key: ValueKey(resultsId),
      child: CustomScrollView(
        key: PageStorageKey(resultsId),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          if (mode == AnimeViewMode.grid)
            SliverAnimeGrid(items: results, onTap: onOpen)
          else
            SliverAnimeList(items: results, onTap: onOpen),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }
}
