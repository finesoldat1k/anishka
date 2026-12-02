import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:anishka/ui/icons/app_icons.dart';
import 'package:provider/provider.dart';

import '../../core/models/shikimori_anime.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/search_store.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_scroll_behavior.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/layout.dart';
import '../../ui/widgets/anime_card.dart';
import '../../ui/widgets/anime_list_tile.dart';
import '../../ui/widgets/app_image.dart';
import '../../ui/widgets/app_ink_well.dart';
import '../../ui/widgets/state_views.dart';
import '../../ui/widgets/view_toggle.dart';
import '../../ui/widgets/app_back_button.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _suggestions = [
    'магическая битва',
    'атака титанов',
    'фрирен',
    'человек-бензопила',
    'клинок, рассекающий демонов',
  ];
  static const _debounceDuration = Duration(milliseconds: 360);

  final _controller = TextEditingController();
  final _focusNode = FocusNode(debugLabel: 'search');
  Timer? _debounce;
  int _request = 0;

  String _query = '';
  bool _loading = false;
  String? _error;
  List<ShikimoriAnime> _results = const [];
  AnimeViewMode get _mode => context.read<AppSettingsStore>().viewMode;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focusNode.removeListener(_onFocusChanged);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetResults() {
    _results = const [];
    _loading = false;
    _error = null;
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _request++;
    final query = value.trim();

    if (query.isEmpty) {
      setState(() {
        _query = '';
        _resetResults();
      });
      return;
    }

    setState(() {
      _query = query;
      _loading = true;
      _error = null;
    });

    final token = _request;
    _debounce = Timer(_debounceDuration, () => _run(query, token));
  }

  void _submit(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query.isEmpty) return;
    setState(() {
      _query = query;
      _loading = true;
      _error = null;
    });
    _run(query, ++_request);
  }

  void _useSuggestion(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    _focusNode.requestFocus();
    _submit(value);
  }

  void _clear() {
    _debounce?.cancel();
    _request++;
    _controller.clear();
    _focusNode.requestFocus();
    setState(() {
      _query = '';
      _resetResults();
    });
  }

  void _removeHistoryItem(String query) {
    context.read<SearchStore>().removeFromHistory(query);
  }

  Future<void> _run(String query, int token) async {
    final repository = context.read<AppServices>().repository;
    try {
      final results = await repository.searchShikimori(query);
      if (!mounted || token != _request) return;
      setState(() {
        _results = results;
        _loading = false;
        _error = null;
      });
      if (!mounted) return;
      context.read<SearchStore>().addToHistory(query);
    } catch (error) {
      if (!mounted || token != _request) return;
      setState(() {
        _results = const [];
        _loading = false;
        _error = userMessage(error);
      });
    }
  }

  void _open(ShikimoriAnime anime) {
    context.read<SearchStore>().addVisited(anime);
    context.push('/anime/shikimori/${anime.id}', extra: anime);
  }

  void _openVisited(VisitedAnime anime) {
    if (anime.isShikimori) {
      context.push('/anime/shikimori/${anime.id}');
    } else {
      context.push('/anime/${anime.id}');
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  String _statusText() {
    if (_query.isEmpty) return 'поиск по каталогу';
    final query = _query.toLowerCase();
    if (_loading) return 'ищем «$query»';
    if (_error != null) return 'не удалось выполнить поиск';
    return '${releasesLabel(_results.length)} по запросу «$query»';
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AppSettingsStore>();
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final padding = pagePadding(width);
    final short =
        media.size.height - media.viewInsets.bottom - media.padding.vertical <
        300;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AppBackScope(
        onBack: _back,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      12,
                      padding,
                      short ? 8 : 12,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 60),
                        Expanded(child: _buildSearchField()),
                      ],
                    ),
                  ),
                  if (!short)
                    Padding(
                      padding: EdgeInsets.fromLTRB(padding, 4, padding, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _statusText(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.body,
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ViewToggle(
                            mode: _mode,
                            onChanged: context
                                .read<AppSettingsStore>()
                                .setViewMode,
                          ),
                        ],
                      ),
                    ),
                  if (!short) const SizedBox(height: 14),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(padding, 0, padding, 0),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: _content(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _focusNode.requestFocus,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _focusNode.hasFocus
                ? AppColors.planned.withValues(alpha: 0.55)
                : AppColors.border,
          ),
          boxShadow: [
            BoxShadow(
              color: _focusNode.hasFocus
                  ? AppColors.planned.withValues(alpha: 0.14)
                  : Colors.black.withValues(alpha: 0.22),
              blurRadius: 26,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            const AppIcon(
              AppIcons.magnifyingGlass,
              size: 20,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                textInputAction: TextInputAction.search,
                cursorColor: AppColors.planned,
                style: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 14,
                  color: AppColors.text,
                ),
                decoration: const InputDecoration(
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: 'название аниме',
                  hintStyle: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 14,
                    color: AppColors.textFaint,
                  ),
                ),
                onChanged: _onChanged,
                onSubmitted: _submit,
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                ),
              ),
            if (_controller.text.isNotEmpty)
              IconButton(
                tooltip: 'очистить',
                onPressed: _clear,
                splashRadius: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const AppIcon(
                  AppIcons.x,
                  size: 17,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    if (_query.isEmpty) {
      // Слушаем SearchStore только там, где он реально нужен.
      final searchStore = context.watch<SearchStore>();
      return _SearchStart(
        key: const ValueKey('start'),
        suggestions: _suggestions,
        history: searchStore.history,
        visited: searchStore.visited,
        onSuggestion: _useSuggestion,
        onHistoryTap: _useSuggestion,
        onHistoryRemove: _removeHistoryItem,
        onVisitedTap: _openVisited,
        onClearHistory: searchStore.history.isNotEmpty
            ? searchStore.clearHistory
            : null,
        onClearVisited: searchStore.visited.isNotEmpty
            ? searchStore.clearVisited
            : null,
      );
    }
    if (_error != null) {
      return ErrorState(
        key: const ValueKey('error'),
        message: _error!,
        onRetry: () => _submit(_query),
      );
    }
    if (_loading) {
      return _mode == AnimeViewMode.grid
          ? const _SearchGridSkeleton(key: ValueKey('loading-grid'))
          : const _SearchListSkeleton(key: ValueKey('loading-list'));
    }
    if (_results.isEmpty) {
      return EmptyState(
        key: const ValueKey('empty'),
        icon: AppIcons.magnifyingGlassMinus,
        title: 'ничего не нашлось',
        message: 'попробуйте другое название или проверьте раскладку.',
        actionLabel: 'очистить поиск',
        onAction: _clear,
      );
    }

    final resultsId = 'results-$_query-${_mode.name}';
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
          if (_mode == AnimeViewMode.grid)
            SliverAnimeGrid(items: _results, onTap: _open)
          else
            SliverAnimeList(items: _results, onTap: _open),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      ),
    );
  }
}

class _SearchStart extends StatelessWidget {
  const _SearchStart({
    super.key,
    required this.suggestions,
    required this.history,
    required this.visited,
    required this.onSuggestion,
    required this.onHistoryTap,
    required this.onHistoryRemove,
    required this.onVisitedTap,
    this.onClearHistory,
    this.onClearVisited,
  });

  final List<String> suggestions;
  final List<String> history;
  final List<VisitedAnime> visited;
  final ValueChanged<String> onSuggestion;
  final ValueChanged<String> onHistoryTap;
  final ValueChanged<String> onHistoryRemove;
  final ValueChanged<VisitedAnime> onVisitedTap;
  final VoidCallback? onClearHistory;
  final VoidCallback? onClearVisited;

  @override
  Widget build(BuildContext context) {
    return AppWheelScroll(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionHeader(label: 'попробуйте'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final suggestion in suggestions)
                    _SuggestionChip(
                      label: suggestion,
                      onTap: () => onSuggestion(suggestion),
                    ),
                ],
              ),
              if (history.isNotEmpty) ...[
                const SizedBox(height: 28),
                _SectionHeader(
                  label: 'история поиска',
                  onClear: onClearHistory,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in history)
                      _HistoryChip(
                        label: item,
                        onTap: () => onHistoryTap(item),
                        onRemove: () => onHistoryRemove(item),
                      ),
                  ],
                ),
              ],
              if (visited.isNotEmpty) ...[
                const SizedBox(height: 28),
                _SectionHeader(
                  label: 'недавно посещённые',
                  onClear: onClearVisited,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in visited)
                      _VisitedChip(
                        anime: item,
                        onTap: () => onVisitedTap(item),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, this.onClear});

  final String label;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: AppFonts.body,
              fontWeight: FontWeight.w600,
              fontSize: 11,
              letterSpacing: 0.6,
              color: AppColors.textFaint,
            ),
          ),
        ),
        if (onClear != null)
          TextButton(
            onPressed: onClear,
            child: const Text(
              'очистить',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 11,
                color: AppColors.planned,
              ),
            ),
          ),
      ],
    );
  }
}

class _HistoryChip extends StatelessWidget {
  const _HistoryChip({
    required this.label,
    required this.onTap,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: const BorderSide(color: AppColors.border),
      ),
      child: AppInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.only(left: 14, right: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 12,
                    color: AppColors.textSoft,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              AppInkWell(
                label: 'удалить «$label» из истории',
                onTap: onRemove,
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  width: 44,
                  height: 48,
                  child: AppIcon(
                    AppIcons.x,
                    size: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisitedChip extends StatelessWidget {
  const _VisitedChip({required this.anime, required this.onTap});

  final VisitedAnime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (anime.posterUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AppImage(
                  url: anime.posterUrl!,
                  width: 100,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 100,
                height: 150,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const AppIcon(
                  AppIcons.filmStrip,
                  color: AppColors.textMuted,
                ),
              ),
            const SizedBox(height: 6),
            Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w500,
                fontSize: 11,
                color: AppColors.text,
              ),
            ),
            if (anime.year != null) ...[
              const SizedBox(height: 2),
              Text(
                '${anime.year}',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: const BorderSide(color: AppColors.border),
      ),
      child: AppInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 12,
              color: AppColors.textSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchGridSkeleton extends StatelessWidget {
  const _SearchGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeGridSkeleton()],
    );
  }
}

class _SearchListSkeleton extends StatelessWidget {
  const _SearchListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      slivers: [SliverAnimeListSkeleton()],
    );
  }
}
