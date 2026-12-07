import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/app_refresh.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/voices/view_models/voiceover_view_model.dart';
import 'package:anishka/ui/voices/widgets/voice_catalog.dart';
import 'package:anishka/ui/voices/widgets/voice_option_tile.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class VoiceoverScreen extends StatefulWidget {
  const VoiceoverScreen({super.key, this.animeWithSources, this.shikimoriId});

  final AnimeWithSources? animeWithSources;
  final int? shikimoriId;

  @override
  State<VoiceoverScreen> createState() => _VoiceoverScreenState();
}

class _VoiceoverScreenState extends State<VoiceoverScreen> {
  late VoiceoverViewModel _model;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _createModel();
  }

  void _createModel() {
    final services = context.read<AppServices>();
    _model = VoiceoverViewModel(
      repository: services.repository,
      sourcePreferences: services,
      library: context.read<LibraryStore>(),
      settings: context.read<PlaybackSettingsStore>(),
      animeId: widget.shikimoriId,
      anime: widget.animeWithSources,
    );
    if (_model.shouldLoad) _model.load();
  }

  @override
  void didUpdateWidget(covariant VoiceoverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldId =
        oldWidget.shikimoriId ?? oldWidget.animeWithSources?.shikimoriAnime.id;
    final newId =
        widget.shikimoriId ?? widget.animeWithSources?.shikimoriAnime.id;
    // A player return carries only the chosen source. Retain the full catalog
    // and its filters while this route still refers to the same anime.
    if (oldId == newId) return;
    _model.dispose();
    _searchController.clear();
    _createModel();
  }

  @override
  void dispose() {
    _model.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _openVoice(AnimeSource source) {
    final anime = _model.anime;
    if (anime == null) return;
    _model.rememberVoice(source);
    context.push(
      '/anime/shikimori/${anime.shikimoriAnime.id}/voices/${Uri.encodeComponent(source.voiceover.id)}/episodes',
      extra: anime,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final anime = _model.anime;
      final catalog = _model.catalog;
      final library = context.read<LibraryStore>();
      return DiscordActivityScope(
        activity: anime == null
            ? null
            : DiscordActivity.anime(
                title: anime.displayTitle,
                posterUrl: anime.posterUrl,
                action: DiscordAnimeAction.voices,
              ),
        child: AppPage(
          onBack: _back,
          child: SkeletonRegion(
            child: SafeArea(
              bottom: false,
              child: AppRefresh(
                onRefresh: () => _model.load(refresh: true),
                child: VoiceCatalog(
                  animeId: _model.animeId,
                  title: anime?.displayTitle ?? 'выбор перевода',
                  posterUrl: anime?.posterUrl,
                  showHeaderLoading: _model.loading && anime == null,
                  loading: _model.loading,
                  error: _model.error,
                  sources: catalog.sources,
                  filteredSources: catalog.filteredSources,
                  groups: catalog.groups,
                  language: _model.language,
                  kind: _model.kind,
                  searchController: _searchController,
                  expandedLibraries: _model.expandedLibraries,
                  onLanguageChanged: _model.setLanguage,
                  onKindChanged: _model.setKind,
                  onQueryChanged: _model.setQuery,
                  onResetFilters: () {
                    _searchController.clear();
                    _model.resetFilters();
                  },
                  onRetry: () => _model.load(refresh: true),
                  onToggleLibrary: _model.toggleLibrary,
                  voiceBuilder: (group, source, compact) {
                    final progress = library.progressFor(source.release.id);
                    final current = progress?.voice == source.voiceover.id;
                    return VoiceOptionTile(
                      key: ValueKey('voice-${group.id}-${source.voiceover.id}'),
                      source: source,
                      current: current,
                      lastEpisode: current ? progress!.episode : null,
                      compact: compact,
                      onTap: () => _openVoice(source),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
