import 'package:anishka/data/models/anime_search_filters.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/search/view_models/search_view_model.dart';
import 'package:anishka/ui/search/widgets/search_content.dart';
import 'package:anishka/ui/search/widgets/search_filters_dialog.dart';
import 'package:anishka/ui/search/widgets/search_header.dart';
import 'package:anishka/utils/layout.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final SearchViewModel _model;
  final _controller = TextEditingController();
  final _focusNode = FocusNode(debugLabel: 'search');

  @override
  void initState() {
    super.initState();
    _model = SearchViewModel(
      repository: context.read<AppServices>().repository,
      history: context.read<SearchStore>(),
    );
    _focusNode.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _onFocusChanged() => setState(() {});

  @override
  void dispose() {
    _model.dispose();
    _focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _useSuggestion(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    _focusNode.requestFocus();
    _model.submit(value);
  }

  void _clear() {
    _controller.clear();
    _focusNode.requestFocus();
    _model.submit('');
  }

  void _resetSearch() {
    _controller.clear();
    _model.clear();
  }

  Future<void> _showFilters() async {
    _focusNode.unfocus();
    final filters = await showDialog<AnimeSearchFilters>(
      context: context,
      builder: (context) => SearchFiltersDialog(
        filters: _model.filters,
        loadGenres: _model.loadGenres,
      ),
    );
    if (mounted && filters != null) await _model.setFilters(filters);
  }

  void _openVisited(VisitedAnime anime) {
    context.push(
      anime.isShikimori ? '/anime/shikimori/${anime.id}' : '/anime/${anime.id}',
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsStore>();
    final media = MediaQuery.of(context);
    final padding = pagePadding(media.size.width);
    // The corner button needs 16 + 48 px, plus a 12 px gap to the search field.
    final backBelowSearch =
        pageGutter(
          media.size.width - media.padding.horizontal,
          maxWidth: kMaxContentWidth,
        ) <
        76;
    final short =
        media.size.height - media.viewInsets.bottom - media.padding.vertical <
        300;

    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) => AppPage(
        onBack: _back,
        showBackButton: !backBelowSearch,
        child: RightEdgeScrollbarScope(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                child: Column(
                  children: [
                    SearchHeader(
                      padding: padding,
                      short: short,
                      status: _model.statusText,
                      mode: settings.viewMode,
                      controller: _controller,
                      focusNode: _focusNode,
                      loading: _model.loading,
                      onBack: backBelowSearch ? _back : null,
                      onChanged: _model.changeQuery,
                      onSubmitted: _model.submit,
                      onClear: _clear,
                      onModeChanged: settings.setViewMode,
                      filtersCount: _model.filters.activeCount,
                      onFilters: _showFilters,
                      onSettings: () => context.push('/settings'),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(padding, 0, padding, 0),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: _content(context, settings.viewMode),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, AnimeViewMode mode) {
    final history = !_model.hasSearch ? context.watch<SearchStore>() : null;
    return SearchContent(
      query: _model.query,
      filters: _model.filters,
      loading: _model.loading,
      error: _model.error,
      results: _model.results,
      mode: mode,
      suggestions: SearchViewModel.suggestions,
      history: history?.history ?? const [],
      visited: history?.visited ?? const [],
      onSuggestion: _useSuggestion,
      onHistoryRemove: context.read<SearchStore>().removeFromHistory,
      onVisitedTap: _openVisited,
      onClearHistory: history?.history.isNotEmpty == true
          ? history!.clearHistory
          : null,
      onClearVisited: history?.visited.isNotEmpty == true
          ? history!.clearVisited
          : null,
      onRetry: () => _model.submit(_model.query),
      onClear: _resetSearch,
      onOpen: (anime) {
        _model.rememberVisited(anime);
        context.push('/anime/shikimori/${anime.id}', extra: anime);
      },
    );
  }
}
