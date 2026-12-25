import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/discord_activity.dart';
import 'package:anishka/data/services/app_services.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/widgets/app_page.dart';
import 'package:anishka/ui/core/widgets/discord_activity_scope.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/voices/view_models/voiceover_view_model.dart';
import 'package:anishka/ui/voices/widgets/voice_catalog.dart';
import 'package:flutter/services.dart';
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
  final _searchFocus = FocusNode();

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
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _focusSearch() {
    if (_searchFocus.context == null) return;
    _searchFocus.requestFocus();
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _searchController.text.length,
    );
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
    final saved = context.read<LibraryStore>().progressFor(
      anime.shikimoriAnime.id,
    );
    final episode = saved?.continuationIn(source.episodes);
    final reveal = episode == null ? '' : '?episode=$episode';
    _model.rememberVoice(source);
    context.push(
      '/anime/shikimori/${anime.shikimoriAnime.id}/voices/'
      '${Uri.encodeComponent(source.voiceover.id)}/episodes$reveal',
      extra: anime,
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _focusSearch,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _focusSearch,
    },
    child: FocusScope(
      // Resuming builds this parent underneath the active episode list.
      // Enable search shortcuts only once the picker itself is visible.
      autofocus: ModalRoute.isCurrentOf(context) ?? true,
      child: ListenableBuilder(
        listenable: _model,
        builder: (context, _) {
          final anime = _model.anime;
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
                  child: VoiceCatalog(
                    key: ValueKey(_model.animeId),
                    model: _model,
                    searchController: _searchController,
                    searchFocus: _searchFocus,
                    onOpenVoice: _openVoice,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
