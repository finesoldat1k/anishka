import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/home/view_models/ongoing_view_model.dart';
import 'package:anishka/ui/home/widgets/ongoing_catalog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class OngoingView extends StatefulWidget {
  const OngoingView({super.key, required this.onOpen, required this.grid});

  final void Function(ShikimoriAnime anime) onOpen;
  final bool grid;

  @override
  State<OngoingView> createState() => _OngoingViewState();
}

class _OngoingViewState extends State<OngoingView> {
  late final OngoingViewModel _model;
  final ScrollController _scrollController = AppWheelScrollController();
  bool _loadMoreCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    _model = OngoingViewModel(
      repository: context.read<AppServices>().repository,
    )..addListener(_onModelChanged);
    _model.load();
    _scrollController.addListener(_scheduleLoadMoreCheck);
  }

  void _onModelChanged() {
    _scheduleLoadMoreCheck();
    final message = _model.takeNotice();
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
    _model.dispose();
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
          listenable: _model,
          builder: (context, _) => OngoingCatalog(
            items: _model.items,
            grid: widget.grid,
            loading: _model.loading,
            loadingMore: _model.loadingMore,
            refreshing: _model.refreshing,
            error: _model.error,
            loadMoreError: _model.loadMoreError,
            scrollController: _scrollController,
            onRetry: _model.load,
            onLoadMoreRetry: () => _model.loadMore(retry: true),
            onRefresh: () => _model.load(refresh: true),
            onOpen: widget.onOpen,
          ),
        ),
      );
}
