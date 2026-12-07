import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/home/view_models/ongoing_view_model.dart';
import 'package:anishka/ui/home/widgets/ongoing_catalog.dart';
import 'package:anishka/ui/home/widgets/ongoing_section.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class OngoingView extends StatefulWidget {
  const OngoingView({
    super.key,
    required this.onOpen,
    required this.grid,
    this.ongoingOnly = false,
    this.model,
    this.onClearSearch,
  });

  final void Function(ShikimoriAnime anime) onOpen;
  final bool grid;
  final bool ongoingOnly;
  final OngoingViewModel? model;
  final VoidCallback? onClearSearch;

  @override
  State<OngoingView> createState() => _OngoingViewState();
}

class _OngoingViewState extends State<OngoingView> {
  late final OngoingViewModel _model;
  late final OngoingViewModel? _ongoing;
  late final Listenable _changes;
  final ScrollController _scrollController = AppWheelScrollController();
  bool _loadMoreCheckScheduled = false;
  String _lastQuery = '';

  @override
  void initState() {
    super.initState();
    _model =
        widget.model ??
        OngoingViewModel(
          repository: context.read<AppServices>().repository,
          status: widget.ongoingOnly ? 'ongoing' : null,
        );
    _model.addListener(_onModelChanged);
    _lastQuery = _model.query;
    _ongoing = widget.ongoingOnly
        ? null
        : (OngoingViewModel(
            repository: context.read<AppServices>().repository,
            pageSize: 50,
            status: 'ongoing',
          )..addListener(_onOngoingChanged));
    _changes = Listenable.merge([_model, _ongoing]);
    if (widget.model == null) _model.load();
    _ongoing?.load();
    _scrollController.addListener(_scheduleLoadMoreCheck);
  }

  void _onModelChanged() {
    if (_model.query != _lastQuery) {
      _lastQuery = _model.query;
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    }
    _scheduleLoadMoreCheck();
    _showNotice(_model);
  }

  void _onOngoingChanged() {
    _scheduleLoadMoreCheck();
    _showNotice(_ongoing!);
  }

  void _showNotice(OngoingViewModel model) {
    final message = model.takeNotice();
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    await Future.wait([
      _model.load(refresh: true),
      if (_ongoing case final ongoing?) ongoing.load(refresh: true),
    ]);
  }

  void _scheduleLoadMoreCheck() {
    if (_loadMoreCheckScheduled) return;
    _loadMoreCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadMoreCheckScheduled = false;
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      if (position.hasContentDimensions && position.extentAfter <= 640) {
        _model.loadMore();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _model.removeListener(_onModelChanged);
    if (widget.model == null) _model.dispose();
    _ongoing?.dispose();
    _scrollController
      ..removeListener(_scheduleLoadMoreCheck)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical) {
            _scheduleLoadMoreCheck();
          }
          return false;
        },
        child: ListenableBuilder(
          listenable: _changes,
          child: _ongoing == null
              ? null
              : ListenableBuilder(
                  listenable: _ongoing,
                  builder: (context, _) => OngoingSection(
                    items: _ongoing.items,
                    grid: widget.grid,
                    loading: _ongoing.loading,
                    error: _ongoing.error,
                    refreshing: _ongoing.refreshing,
                    onRefresh: () => _ongoing.load(refresh: true),
                    onRetry: _ongoing.load,
                    onSeeAll: () => context.push('/ongoing'),
                    onOpen: widget.onOpen,
                  ),
                ),
          builder: (context, ongoingSection) => OngoingCatalog(
            items: _model.items,
            grid: widget.grid,
            loading: _model.loading,
            loadingMore: _model.loadingMore,
            refreshing: _model.refreshing || (_ongoing?.refreshing ?? false),
            error: _model.error,
            loadMoreError: _model.loadMoreError,
            ongoingOnly: widget.ongoingOnly,
            ongoingSection: ongoingSection,
            query: _model.query,
            onClearSearch: widget.onClearSearch,
            scrollController: _scrollController,
            onRetry: _model.load,
            onLoadMoreRetry: () => _model.loadMore(retry: true),
            onRefresh: _refresh,
            onOpen: widget.onOpen,
          ),
        ),
      );
}
