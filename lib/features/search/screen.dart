import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/shikimori_anime.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/search_store.dart';
import '../../core/storage/app_settings_store.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/layout.dart';
import '../../ui/widgets/app_page.dart';
import 'widgets/content.dart';
import 'widgets/header.dart';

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

    return AppPage(
      onBack: _back,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
            child: Column(
              children: [
                SearchHeader(
                  padding: padding,
                  short: short,
                  status: _statusText(),
                  mode: _mode,
                  controller: _controller,
                  focusNode: _focusNode,
                  loading: _loading,
                  onChanged: _onChanged,
                  onSubmitted: _submit,
                  onClear: _clear,
                  onModeChanged: context.read<AppSettingsStore>().setViewMode,
                ),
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
    );
  }

  Widget _content() {
    // Search history is observed only while the empty-query view is visible.
    final searchStore = _query.isEmpty ? context.watch<SearchStore>() : null;
    return SearchContent(
      query: _query,
      loading: _loading,
      error: _error,
      results: _results,
      mode: _mode,
      suggestions: _suggestions,
      history: searchStore?.history ?? const [],
      visited: searchStore?.visited ?? const [],
      onSuggestion: _useSuggestion,
      onHistoryRemove: _removeHistoryItem,
      onVisitedTap: _openVisited,
      onClearHistory: searchStore?.history.isNotEmpty == true
          ? searchStore!.clearHistory
          : null,
      onClearVisited: searchStore?.visited.isNotEmpty == true
          ? searchStore!.clearVisited
          : null,
      onRetry: () => _submit(_query),
      onClear: _clear,
      onOpen: _open,
    );
  }
}
