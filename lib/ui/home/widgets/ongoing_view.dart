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

  @override
  void initState() {
    super.initState();
    _model = OngoingViewModel(
      repository: context.read<AppServices>().repository,
    )..addListener(_showNotice);
    _model.load();
    _scrollController.addListener(_onScroll);
  }

  void _showNotice() {
    final message = _model.takeNotice();
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter <= 640) _model.loadMore();
  }

  @override
  void dispose() {
    _model.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => OngoingCatalog(
      items: _model.items,
      grid: widget.grid,
      loading: _model.loading,
      loadingMore: _model.loadingMore,
      refreshing: _model.refreshing,
      error: _model.error,
      scrollController: _scrollController,
      onRetry: _model.load,
      onRefresh: () => _model.load(refresh: true),
      onOpen: widget.onOpen,
    ),
  );
}
