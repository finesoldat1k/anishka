import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/app_refresh.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/related/view_models/related_view_model.dart';
import 'package:anishka/ui/related/widgets/related_catalog.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class RelatedScreen extends StatefulWidget {
  const RelatedScreen({super.key, this.items, this.shikimoriId, this.title});

  final List<ShikimoriAnime>? items;
  final int? shikimoriId;
  final String? title;

  @override
  State<RelatedScreen> createState() => _RelatedScreenState();
}

class _RelatedScreenState extends State<RelatedScreen> {
  late RelatedViewModel _model;

  @override
  void initState() {
    super.initState();
    _createModel();
  }

  void _createModel() {
    _model = RelatedViewModel(
      repository: context.read<AppServices>().repository,
      animeId: widget.shikimoriId,
      items: widget.items ?? const [],
      title: widget.title,
    );
    if (_model.items.isEmpty) _model.load();
  }

  @override
  void didUpdateWidget(covariant RelatedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shikimoriId == widget.shikimoriId &&
        oldWidget.items == widget.items &&
        oldWidget.title == widget.title) {
      return;
    }
    _model.dispose();
    _createModel();
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => DiscordActivityScope(
      activity: _model.title == null
          ? null
          : DiscordActivity.anime(
              title: _model.title!,
              action: DiscordAnimeAction.related,
            ),
      child: AppPage(
        onBack: _back,
        child: SkeletonRegion(
          child: SafeArea(
            bottom: false,
            child: AppRefresh(
              onRefresh: () => _model.load(refresh: true),
              child: RelatedCatalog(
                animeId: widget.shikimoriId,
                title: _model.title,
                items: _model.items,
                loading: _model.loading,
                error: _model.error,
                onRetry: () => _model.load(refresh: true),
                onOpen: (anime) =>
                    context.push('/anime/shikimori/${anime.id}', extra: anime),
                descriptionFor: _model.descriptionFor,
                descriptionLoadingFor: _model.descriptionLoadingFor,
                onLoadDescription: _model.loadDescription,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
