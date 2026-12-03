import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/models/shikimori_anime.dart';
import '../../../core/repository/unified_repository.dart';
import '../../../core/services/app_services.dart';
import '../../../core/theme/app_scroll_behavior.dart';
import '../../../core/utils/errors.dart';
import 'catalog.dart';

class OngoingView extends StatefulWidget {
  const OngoingView({super.key, required this.onOpen, required this.grid});

  final void Function(ShikimoriAnime anime) onOpen;
  final bool grid;

  @override
  State<OngoingView> createState() => _OngoingViewState();
}

class _OngoingViewState extends State<OngoingView> {
  static const int _pageSize = 30;

  late final UnifiedRepository _repository;
  final ScrollController _scrollController = AppWheelScrollController();
  final List<ShikimoriAnime> _items = [];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _refreshing = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = context.read<AppServices>().repository;
    _scrollController.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter > 640) return;
    _loadMore();
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      setState(() => _refreshing = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final list = await _repository.getPopular(
        refresh: refresh,
        limit: _pageSize,
        page: 1,
        status: 'ongoing',
        order: 'popularity',
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
        _page = 1;
        _hasMore = list.length >= _pageSize;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      if (_items.isEmpty) {
        setState(() => _error = userMessage(error));
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(userMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _refreshing || !_hasMore) return;
    setState(() => _loadingMore = true);

    final nextPage = _page + 1;
    try {
      final list = await _repository.getPopular(
        limit: _pageSize,
        page: nextPage,
        status: 'ongoing',
        order: 'popularity',
      );
      if (!mounted) return;
      final known = _items.map((anime) => anime.id).toSet();
      final fresh = list.where((anime) => known.add(anime.id)).toList();
      setState(() {
        _page = nextPage;
        _hasMore = list.length >= _pageSize && fresh.isNotEmpty;
        _items.addAll(fresh);
      });
    } catch (error) {
      if (!mounted) return;
      // Stop retrying on every scroll tick; pull-to-refresh restarts paging.
      setState(() => _hasMore = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userMessage(error))));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) => OngoingCatalog(
    items: _items,
    grid: widget.grid,
    loading: _loading,
    loadingMore: _loadingMore,
    refreshing: _refreshing,
    error: _error,
    scrollController: _scrollController,
    onRetry: () => _load(),
    onRefresh: () => _load(refresh: true),
    onOpen: widget.onOpen,
  );
}
