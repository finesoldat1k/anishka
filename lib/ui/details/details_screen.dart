import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/navigation/related_route_args.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/details/view_models/details_view_model.dart';
import 'package:anishka/ui/details/widgets/details_content.dart';
import 'package:anishka/ui/details/widgets/details_sections.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class DetailsScreen extends StatefulWidget {
  const DetailsScreen({super.key, required this.shikimoriId, this.preview});

  final int shikimoriId;
  final ShikimoriAnime? preview;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  late DetailsViewModel _model;

  @override
  void initState() {
    super.initState();
    _createModel();
  }

  void _createModel() {
    _model = DetailsViewModel(
      repository: context.read<AppServices>().repository,
      library: context.read<LibraryStore>(),
      history: context.read<SearchStore>(),
      animeId: widget.shikimoriId,
      preview: widget.preview,
    )..addListener(_showNotice);
    _model.load();
  }

  @override
  void didUpdateWidget(covariant DetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shikimoriId == widget.shikimoriId) return;
    _model.dispose();
    _createModel();
  }

  void _showNotice() {
    final message = _model.takeNotice();
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _play() async {
    final model = _model;
    if (model.resuming) return;
    final services = context.read<AppServices>();
    final anime = await model.sourcesForPlayback(services.sourceRevision);
    if (!mounted ||
        model != _model ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final id = widget.shikimoriId;
    final saved = context.read<LibraryStore>().progressFor(id);
    final source = saved == null ? null : anime?.sourceForVoice(saved.voice);
    final episode = source == null
        ? null
        : saved?.continuationIn(source.episodes);
    final voices = '/anime/shikimori/$id/voices';
    // An imperative push adds only the leaf page. Keep the picker in the
    // stack, using the full catalog rather than an early single-source result.
    context.push(voices, extra: model.anime ?? anime);
    if (source != null &&
        episode != null &&
        (anime?.sourceRevision == null ||
            anime?.sourceRevision == services.sourceRevision)) {
      context.push(
        '$voices/${Uri.encodeComponent(source.voiceover.id)}/episodes?episode=$episode',
        extra: anime,
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final anime = _model.anime;
      return DiscordActivityScope(
        activity: anime == null
            ? null
            : DiscordActivity.anime(
                title: anime.displayTitle,
                posterUrl: anime.posterUrl,
              ),
        child: AppPage(
          onBack: _back,
          extendBodyBehindGarland: true,
          child: DetailsContent(
            animeId: widget.shikimoriId,
            loading: _model.loading,
            refreshing: _model.refreshing,
            error: _model.error,
            onRefresh: () => _model.load(refresh: true),
            child: anime == null
                ? null
                : DetailsSections(
                    anime: anime,
                    librarySnapshot: _model.librarySnapshot,
                    loadingDetails: _model.loadingDetails,
                    shikimoriId: widget.shikimoriId,
                    onPlay: _play,
                    resuming: _model.resuming,
                    onToggleFavorite: _model.toggleFavorite,
                    onSelectStatus: _model.selectStatus,
                    onRemoveStatus: () => _model.selectStatus(null),
                    onOpenRelated: (anime) => context.push(
                      '/anime/shikimori/${anime.id}',
                      extra: anime,
                    ),
                    onViewAllRelated: () => context.push(
                      '/anime/shikimori/${widget.shikimoriId}/related',
                      extra: RelatedRouteArgs(
                        items: anime.related,
                        title: anime.displayTitle,
                      ),
                    ),
                  ),
          ),
        ),
      );
    },
  );
}
