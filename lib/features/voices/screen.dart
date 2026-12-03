import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_source.dart';
import '../../core/models/translation.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/playback_settings_store.dart';
import '../../core/utils/errors.dart';
import '../../ui/widgets/app_page.dart';
import '../../ui/widgets/app_refresh.dart';
import '../../ui/widgets/skeleton.dart';
import 'widgets/catalog.dart';
import 'widgets/list.dart';

/// First step of playback: pick a studio / voiceover track.
class VoiceoverScreen extends StatefulWidget {
  const VoiceoverScreen({super.key, this.animeWithSources, this.shikimoriId});

  /// Usually passed through GoRouter `extra`, so no request is needed.
  final AnimeWithSources? animeWithSources;
  final int? shikimoriId;

  @override
  State<VoiceoverScreen> createState() => _VoiceoverScreenState();
}

class _VoiceoverScreenState extends State<VoiceoverScreen> {
  static final _expandedByServices = Expando<Map<int, Set<String>>>();

  late final AppServices _services;
  late final UnifiedRepository _repository;
  final _searchController = TextEditingController();
  AnimeWithSources? _anime;
  bool _loading = false;
  String? _error;
  String _query = '';
  MediaLanguage? _language;
  TranslationKind? _kind;
  final Set<String> _expandedLibraries = {};
  Set<String>? _expandedBeforeFilters;
  bool _checkedCurrentLibrary = false;

  @override
  void initState() {
    super.initState();
    _services = context.read<AppServices>();
    _repository = _services.repository;
    _anime = widget.animeWithSources;
    final animeId = _animeId;
    if (animeId != null) {
      _expandedLibraries.addAll(_savedExpandedLibraries[animeId] ?? const {});
    }
    if (_shouldLoad) _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _shouldLoad =>
      _anime == null ||
      (_anime!.sources.isEmpty && _anime!.hasEpisodes == false);

  int? get _animeId => widget.shikimoriId ?? _anime?.shikimoriAnime.id;

  Future<void> _load({bool refresh = false}) async {
    final id = _animeId;
    if (id == null || id <= 0) {
      setState(() => _error = 'не удалось определить аниме.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final anime = await _repository.getAnimeWithSources(id, refresh: refresh);
      if (!mounted) return;
      setState(() => _anime = anime);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _openVoice(AnimeWithSources anime, AnimeSource source) {
    final voice = source.voiceover;
    // A failed preference write must not prevent opening the episode list.
    unawaited(
      _services
          .recordSourceSelection(source.sourceType)
          .catchError((Object _) {}),
    );
    final settings = context.read<PlaybackSettingsStore>();
    if (voice.translation.audioLanguage != MediaLanguage.unknown) {
      settings.setAudioLanguage(
        AudioLanguagePreference.forLanguage(voice.translation.audioLanguage),
      );
    }
    if (voice.translation.kind == TranslationKind.subtitles) {
      settings.setSubtitles(
        SubtitlePreference.forLanguage(voice.translation.subtitleLanguage),
      );
    }
    final id = anime.shikimoriAnime.id;
    context.push(
      '/anime/shikimori/$id/voices/${Uri.encodeComponent(voice.id)}/episodes',
      extra: anime,
    );
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _language = null;
      _kind = null;
      _query = '';
      _expandedLibraries
        ..clear()
        ..addAll(_expandedBeforeFilters ?? const {});
      _expandedBeforeFilters = null;
    });
    _saveExpandedLibraries();
  }

  void _toggleLibrary(String id) {
    setState(() {
      final expanded = !_expandedLibraries.remove(id);
      if (expanded) _expandedLibraries.add(id);
      final previous = _expandedBeforeFilters;
      if (_hasFilters && previous != null) {
        if (expanded) {
          previous.add(id);
        } else {
          previous.remove(id);
        }
      }
    });
    _saveExpandedLibraries();
  }

  void _saveExpandedLibraries() {
    final id = _animeId;
    if (id == null) return;
    _savedExpandedLibraries[id] = Set.of(
      _hasFilters
          ? (_expandedBeforeFilters ?? _expandedLibraries)
          : _expandedLibraries,
    );
    if (_savedExpandedLibraries.length > 48) {
      _savedExpandedLibraries.remove(_savedExpandedLibraries.keys.first);
    }
  }

  Map<int, Set<String>> get _savedExpandedLibraries =>
      _expandedByServices[_services] ??= {};

  bool get _hasFilters =>
      _language != null || _kind != null || _query.trim().isNotEmpty;

  void _updateFilters(VoidCallback update) {
    final hadFilters = _hasFilters;
    setState(() {
      update();
      final hasFilters = _hasFilters;
      if (!hadFilters && hasFilters) {
        _expandedBeforeFilters = Set.of(_expandedLibraries);
      }
      if (hasFilters) {
        final anime = _anime;
        if (anime != null) {
          _expandedLibraries
            ..clear()
            ..addAll(
              _sourcesFor(anime)
                  .where(_matchesFilters)
                  .map((source) => source.sourceType),
            );
        }
      } else if (hadFilters) {
        _expandedLibraries
          ..clear()
          ..addAll(_expandedBeforeFilters ?? const {});
        _expandedBeforeFilters = null;
      }
    });
    _saveExpandedLibraries();
  }

  bool _matchesFilters(AnimeSource source) {
    final voice = source.voiceover;
    final query = _query.trim().toLowerCase();
    return (_language == null ||
            voice.translation.audioLanguage == _language) &&
        (_kind == null || voice.translation.kind == _kind) &&
        (query.isEmpty ||
            '${voice.title} ${voice.subtitle} ${voice.translation.label}'
                .toLowerCase()
                .contains(query));
  }

  void _expandLastPlayedLibrary(
    AnimeWithSources? anime,
    LibraryStore library,
    List<AnimeSource> sources,
  ) {
    if (_checkedCurrentLibrary || anime == null || sources.isEmpty) return;
    _checkedCurrentLibrary = true;
    final animeId = anime.shikimoriAnime.id;
    if (_savedExpandedLibraries.containsKey(animeId)) return;

    for (final source in sources) {
      final progress = library.progressFor(source.release.id);
      if (progress?.voice != source.voiceover.id) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _expandedLibraries.contains(source.sourceType)) return;
        setState(() => _expandedLibraries.add(source.sourceType));
        _saveExpandedLibraries();
      });
      return;
    }
  }

  List<AnimeSource> _sourcesFor(AnimeWithSources anime) {
    final unique = <String, AnimeSource>{};
    for (final source in anime.sources) {
      if (source.episodes.isEmpty) continue;
      unique.putIfAbsent(source.voiceover.id, () => source);
    }
    return unique.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final anime = _anime;
    final library = context.watch<LibraryStore>();
    final settings = context.watch<PlaybackSettingsStore>();
    final services = context.watch<AppServices>();

    final sources = anime == null ? <AnimeSource>[] : _sourcesFor(anime);
    _expandLastPlayedLibrary(anime, library, sources);
    final providerOrder = {
      for (final (i, id) in services.preferredSourceOrder.indexed) id: i,
    };
    final sourceOrder = {for (final (i, source) in sources.indexed) source: i};
    sources.sort((a, b) {
      final byProvider = (providerOrder[a.sourceType] ?? providerOrder.length)
          .compareTo(providerOrder[b.sourceType] ?? providerOrder.length);
      if (byProvider != 0) return byProvider;
      final preference = settings
          .translationPriority(a.voiceover.translation)
          .compareTo(settings.translationPriority(b.voiceover.translation));
      return preference != 0
          ? preference
          : sourceOrder[a]!.compareTo(sourceOrder[b]!);
    });
    final filtered = sources.where(_matchesFilters).toList();

    final sourceNames = {
      for (final provider in services.allSources)
        provider.id: _sourceDisplayName(provider.id),
    };
    final groupsBySource = <String, List<AnimeSource>>{};
    for (final source in sources) {
      groupsBySource.putIfAbsent(source.sourceType, () => []).add(source);
    }
    final filteredBySource = <String, List<AnimeSource>>{};
    for (final source in filtered) {
      filteredBySource.putIfAbsent(source.sourceType, () => []).add(source);
    }
    final sourceIds = groupsBySource.keys.toList()
      ..sort((a, b) {
        final byProvider = (providerOrder[a] ?? providerOrder.length).compareTo(
          providerOrder[b] ?? providerOrder.length,
        );
        if (byProvider != 0) return byProvider;
        return a.compareTo(b);
      });
    final groups = [
      for (final id in sourceIds)
        if ((filteredBySource[id] ?? <AnimeSource>[]).isNotEmpty)
          VoiceGroup(
            id: id,
            name: sourceNames[id] ?? _sourceDisplayName(id),
            sources: groupsBySource[id]!,
            visibleSources: filteredBySource[id]!,
          ),
    ];

    return AppPage(
      onBack: _back,
      child: SkeletonRegion(
        child: SafeArea(
          bottom: false,
          child: AppRefresh(
            onRefresh: () => _load(refresh: true),
            child: VoiceCatalog(
              animeId: widget.shikimoriId ?? anime?.shikimoriAnime.id,
              title: anime?.displayTitle ?? 'выбор перевода',
              posterUrl: anime?.posterUrl,
              showHeaderLoading: _loading && anime == null,
              loading: _loading,
              error: _error,
              sources: sources,
              filteredSources: filtered,
              groups: groups,
              language: _language,
              kind: _kind,
              searchController: _searchController,
              expandedLibraries: _expandedLibraries,
              onLanguageChanged: (value) =>
                  _updateFilters(() => _language = value),
              onKindChanged: (value) => _updateFilters(() => _kind = value),
              onQueryChanged: (value) => _updateFilters(() => _query = value),
              onResetFilters: _resetFilters,
              onRetry: () => _load(refresh: true),
              onToggleLibrary: _toggleLibrary,
              voiceBuilder: (group, source, compact) {
                final progress = library.progressFor(source.release.id);
                final isCurrent =
                    progress != null && progress.voice == source.voiceover.id;
                return VoiceOptionTile(
                  key: ValueKey('voice-${group.id}-${source.voiceover.id}'),
                  source: source,
                  current: isCurrent,
                  lastEpisode: isCurrent ? progress.episode : null,
                  compact: compact,
                  onTap: () => _openVoice(anime!, source),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String _sourceDisplayName(String id) => switch (id.toLowerCase()) {
  'anilibria' => 'anilibria',
  'yani' => 'yani',
  'kodik' => 'kodik',
  'hdrezka' => 'hdrezka',
  'animevost' => 'animevost',
  'sameband' => 'sameband',
  'anilibme' => 'anilib.me',
  'sibnet' => 'sibnet',
  _ => id.toLowerCase(),
};
