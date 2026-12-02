import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:anishka/ui/icons/app_icons.dart';
import 'package:provider/provider.dart';

import '../../core/models/anime_source.dart';
import '../../core/models/translation.dart';
import '../../core/repository/unified_repository.dart';
import '../../core/services/app_services.dart';
import '../../core/storage/library_store.dart';
import '../../core/storage/playback_settings_store.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_scroll_behavior.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/layout.dart';
import '../../ui/widgets/app_image.dart';
import '../../ui/widgets/app_ink_well.dart';
import '../../ui/widgets/app_back_button.dart';
import '../../ui/widgets/skeleton.dart';
import '../../ui/widgets/source_note.dart';
import '../../ui/widgets/state_views.dart';
import '../../ui/widgets/preference_card.dart';
import '../../ui/widgets/voice_avatar.dart';
import 'widgets/subpage_header.dart';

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
    Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final padding = pagePadding(width);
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
          _SourceLibraryData(
            id: id,
            name: sourceNames[id] ?? _sourceDisplayName(id),
            sources: groupsBySource[id]!,
            visibleSources: filteredBySource[id]!,
          ),
    ];

    final title = anime?.displayTitle ?? 'выбор перевода';
    final poster = anime?.posterUrl;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: AppBackScope(
        onBack: _back,
        child: SkeletonRegion(
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              color: AppColors.accentBright,
              backgroundColor: AppColors.surfaceHigh,
              child: AppWheelScroll(
                child: CustomScrollView(
                  key: PageStorageKey(
                    'voices-${widget.shikimoriId ?? anime?.shikimoriAnime.id}',
                  ),
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: _loading && anime == null
                              ? SubpageHeaderSkeleton(compact: compact)
                              : SubpageHeader(
                                  eyebrow: 'воспроизведение · шаг 1',
                                  title: title,
                                  subtitle: sources.isEmpty
                                      ? 'озвучка, оригинал и субтитры'
                                      : '${sources.length} ${_voicesLabel(sources.length)} · '
                                            '${groups.length} ${_librariesLabel(groups.length)}',
                                  compact: compact,
                                  leading: poster == null || poster.isEmpty
                                      ? null
                                      : SizedBox(
                                          width: compact ? 42 : 50,
                                          child: AspectRatio(
                                            aspectRatio: 2 / 3,
                                            child: AppImage(
                                              url: poster,
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                              memCacheWidth: 150,
                                            ),
                                          ),
                                        ),
                                ),
                        ),
                      ),
                    ),
                    if (_loading && sources.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            pageGutter(width, maxWidth: 980),
                            18,
                            pageGutter(width, maxWidth: 980),
                            0,
                          ),
                          child: const TranslationFiltersSkeleton(),
                        ),
                      )
                    else if (sources.length > 1)
                      SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                padding,
                                18,
                                padding,
                                0,
                              ),
                              child: _TranslationFilters(
                                sources: sources,
                                language: _language,
                                kind: _kind,
                                onLanguageChanged: (value) =>
                                    _updateFilters(() => _language = value),
                                onKindChanged: (value) =>
                                    _updateFilters(() => _kind = value),
                                searchController: _searchController,
                                onQueryChanged: (value) =>
                                    _updateFilters(() => _query = value),
                                onReset: _resetFilters,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_error != null)
                      SliverToBoxAdapter(
                        child: ErrorState(
                          message: _error!,
                          compact: true,
                          onRetry: () => _load(refresh: true),
                        ),
                      )
                    else if (_loading && sources.isEmpty)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          pageGutter(width, maxWidth: 980),
                          22,
                          pageGutter(width, maxWidth: 980),
                          0,
                        ),
                        sliver: SliverSkeletonList(
                          itemExtent:
                              (compact ? 144 : 152) *
                              (MediaQuery.textScalerOf(context).scale(14) / 14)
                                  .clamp(1.0, double.infinity),
                          itemBuilder: (context, index) =>
                              VoiceTileSkeleton(compact: compact),
                        ),
                      )
                    else if (sources.isEmpty)
                      SliverToBoxAdapter(
                        child: EmptyState(
                          icon: AppIcons.waveform,
                          title: 'переводы пока не найдены',
                          message:
                              'для этого тайтла не нашлось доступных вариантов просмотра. '
                              'попробуйте обновить страницу позже.',
                          actionLabel: 'обновить',
                          onAction: () => _load(refresh: true),
                          compact: true,
                        ),
                      )
                    else ...[
                      if (filtered.isEmpty)
                        SliverToBoxAdapter(
                          child: EmptyState(
                            icon: AppIcons.magnifyingGlassMinus,
                            title: 'ничего не найдено',
                            message: 'попробуйте другой язык, тип перевода или поисковый запрос.',
                            actionLabel: 'сбросить фильтры',
                            onAction: _resetFilters,
                            compact: true,
                          ),
                        )
                      else
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            pageGutter(width, maxWidth: 980),
                            22,
                            pageGutter(width, maxWidth: 980),
                            0,
                          ),
                          sliver: SliverList.separated(
                            itemCount: groups.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final group = groups[index];
                              final expanded = _expandedLibraries.contains(
                                group.id,
                              );
                              return _SourceLibraryCard(
                                key: PageStorageKey(
                                  'voice-library-${anime?.shikimoriAnime.id}-${group.id}',
                                ),
                                name: group.name,
                                sources: group.sources,
                                visibleSources: group.visibleSources,
                                expanded: expanded,
                                compact: compact,
                                onToggle: () => _toggleLibrary(group.id),
                                itemBuilder: (source) {
                                  final progress = library.progressFor(
                                    source.release.id,
                                  );
                                  final isCurrent =
                                      progress != null &&
                                      progress.voice == source.voiceover.id;
                                  return _VoiceTile(
                                    key: ValueKey(
                                      'voice-${group.id}-${source.voiceover.id}',
                                    ),
                                    source: source,
                                    current: isCurrent,
                                    lastEpisode: isCurrent
                                        ? progress.episode
                                        : null,
                                    compact: compact,
                                    onTap: () => _openVoice(anime!, source),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 980),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: SourceNote(
                                padding: EdgeInsets.only(top: 30, bottom: 30),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _voicesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'вариант перевода';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'варианта перевода';
    }
    return 'вариантов перевода';
  }

  String _librariesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'источник';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'источника';
    }
    return 'источников';
  }
}

class _SourceLibraryData {
  const _SourceLibraryData({
    required this.id,
    required this.name,
    required this.sources,
    required this.visibleSources,
  });

  final String id;
  final String name;
  final List<AnimeSource> sources;
  final List<AnimeSource> visibleSources;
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

class _VoiceSearch extends StatelessWidget {
  const _VoiceSearch({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    style: TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 13,
      color: AppColors.text,
    ),
    decoration: InputDecoration(
      isDense: true,
      hintText: 'найти студию или перевод',
      fillColor: AppColors.backgroundLift,
      prefixIcon: AppIcon(
        AppIcons.magnifyingGlass,
        size: 18,
        color: AppColors.textMuted,
      ),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'очистить поиск',
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: const AppIcon(AppIcons.x, size: 17),
            ),
    ),
  );
}

class _TranslationFilters extends StatelessWidget {
  const _TranslationFilters({
    required this.sources,
    required this.language,
    required this.kind,
    required this.onLanguageChanged,
    required this.onKindChanged,
    required this.searchController,
    required this.onQueryChanged,
    required this.onReset,
  });

  final List<AnimeSource> sources;
  final MediaLanguage? language;
  final TranslationKind? kind;
  final ValueChanged<MediaLanguage?> onLanguageChanged;
  final ValueChanged<TranslationKind?> onKindChanged;
  final TextEditingController searchController;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final languages = MediaLanguage.values
        .where(
          (value) => sources.any(
            (source) => source.voiceover.translation.audioLanguage == value,
          ),
        )
        .toList();
    final kinds = TranslationKind.values
        .where(
          (value) => sources.any(
            (source) => source.voiceover.translation.kind == value,
          ),
        )
        .toList();

    return PreferenceCard(
      title: 'варианты просмотра',
      subtitle: 'язык аудио и тип перевода',
      icon: AppIcons.funnel,
      trailing:
          language != null || kind != null || searchController.text.isNotEmpty
          ? IconButton(
              tooltip: 'сбросить фильтры',
              icon: const AppIcon(AppIcons.arrowCounterClockwise, size: 18),
              onPressed: onReset,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final scrollable = constraints.maxWidth < 480 * scale;
              final audio = _FilterGroup(
                label: 'язык аудио',
                scrollable: scrollable,
                children: [
                  PreferenceChip(
                    label: 'все',
                    selected: language == null,
                    onPressed: () => onLanguageChanged(null),
                  ),
                  for (final value in languages)
                    PreferenceChip(
                      key: ValueKey('audio-filter-${value.code}'),
                      label: value.label,
                      selected: language == value,
                      onPressed: () => onLanguageChanged(value),
                    ),
                ],
              );
              final translations = _FilterGroup(
                label: 'тип перевода',
                scrollable: scrollable,
                children: [
                  PreferenceChip(
                    label: 'все',
                    selected: kind == null,
                    onPressed: () => onKindChanged(null),
                  ),
                  for (final value in kinds)
                    PreferenceChip(
                      key: ValueKey('translation-filter-${value.name}'),
                      label: value.label,
                      selected: kind == value,
                      onPressed: () => onKindChanged(value),
                    ),
                ],
              );
              if (constraints.maxWidth >= 740 * scale) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: audio),
                    const SizedBox(width: 24),
                    Expanded(child: translations),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [audio, const SizedBox(height: 16), translations],
              );
            },
          ),
          if (sources.length > 6) ...[
            const SizedBox(height: 16),
            _VoiceSearch(
              controller: searchController,
              onChanged: onQueryChanged,
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterGroup extends StatelessWidget {
  const _FilterGroup({
    required this.label,
    required this.children,
    this.scrollable = false,
  });

  final String label;
  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: AppColors.textMuted,
        ),
      ),
      const SizedBox(height: 8),
      if (scrollable)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(spacing: 8, children: children),
        )
      else
        Wrap(spacing: 8, runSpacing: 8, children: children),
    ],
  );
}

class _SourceLibraryCard extends StatelessWidget {
  const _SourceLibraryCard({
    super.key,
    required this.name,
    required this.sources,
    required this.visibleSources,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.itemBuilder,
  });

  final String name;
  final List<AnimeSource> sources;
  final List<AnimeSource> visibleSources;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final Widget Function(AnimeSource source) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final episodeCount = visibleSources
        .map((source) => source.episodes.length)
        .fold(0, (largest, count) => count > largest ? count : largest);
    final countLabel = visibleSources.length == sources.length
        ? '${sources.length} ${_voicesLabel(sources.length)}'
        : '${visibleSources.length} из ${sources.length} ${_voicesLabel(sources.length)}';
    final summary = episodeCount == 0
        ? countLabel
        : '$countLabel · до $episodeCount ${_episodesLabel(episodeCount)}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: expanded
            ? AppColors.surface.withValues(alpha: 0.94)
            : AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: expanded ? AppColors.borderStrong : AppColors.border,
        ),
        boxShadow: expanded
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : const [],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: expanded,
            child: AppInkWell(
              key: ValueKey('source-library-header-$name'),
              label: '$name, $summary',
              selected: expanded,
              onTap: onToggle,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 13 : 16,
                  vertical: compact ? 13 : 15,
                ),
                child: Row(
                  children: [
                    VoiceAvatar(
                      title: name,
                      size: compact ? 43 : 48,
                      radius: 14,
                    ),
                    SizedBox(width: compact ? 12 : 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontSize: compact ? 13 : 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.25,
                              height: 1.25,
                              color: AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            summary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontSize: 11,
                              height: 1.35,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: AppIcon(
                        AppIcons.caretDown,
                        size: 19,
                        color: AppColors.textSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 210),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 13 : 16,
                        ),
                        child: const Divider(height: 1),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 10 : 13,
                          11,
                          compact ? 10 : 13,
                          12,
                        ),
                        child: Column(
                          children: [
                            for (final (index, source)
                                in visibleSources.indexed) ...[
                              if (index > 0) const SizedBox(height: 9),
                              itemBuilder(source),
                            ],
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  String _voicesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'вариант';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'варианта';
    }
    return 'вариантов';
  }

  String _episodesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'серия';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'серии';
    }
    return 'серий';
  }
}

class _VoiceTile extends StatefulWidget {
  const _VoiceTile({
    super.key,
    required this.source,
    required this.current,
    required this.lastEpisode,
    required this.compact,
    required this.onTap,
  });

  final AnimeSource source;
  final bool current;
  final int? lastEpisode;
  final bool compact;
  final VoidCallback onTap;

  @override
  State<_VoiceTile> createState() => _VoiceTileState();
}

class _VoiceTileState extends State<_VoiceTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _pressController;
  late final Animation<double> _pressAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _pressAnimation = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    _pressController.forward();
    setState(() => _pressed = true);
  }

  void _handleTapUp(TapUpDetails _) {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  void _handleTapCancel() {
    _pressController.reverse();
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final voice = widget.source.voiceover;
    final episodeCount = widget.source.episodes.length;
    final tone = widget.current ? AppColors.planned : AppColors.accent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() => _hovered = false);
        if (_pressed) {
          _pressController.reverse();
          setState(() => _pressed = false);
        }
      },
      child: ScaleTransition(
        scale: _pressAnimation,
        child: Material(
          color: Colors.transparent,
          child: AppInkWell(
            onTap: widget.onTap,
            onTapDown: _handleTapDown,
            onTapUp: _handleTapUp,
            onTapCancel: _handleTapCancel,
            borderRadius: BorderRadius.circular(16),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 13 : 16,
                vertical: widget.compact ? 12 : 14,
              ),
              decoration: BoxDecoration(
                color: widget.current
                    ? tone.withValues(alpha: 0.07)
                    : _hovered
                    ? AppColors.surfaceHigh
                    : AppColors.surface.withValues(alpha: 0.74),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: widget.current
                      ? tone.withValues(alpha: 0.42)
                      : _hovered
                      ? AppColors.borderStrong
                      : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  VoiceAvatar(
                    title: voice.title,
                    logoUrl: voice.logoUrl,
                    source: voice.source,
                    size: widget.compact ? 46 : 52,
                  ),
                  SizedBox(width: widget.compact ? 13 : 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              voice.title.toLowerCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.display,
                                fontWeight: FontWeight.w600,
                                fontSize: widget.compact ? 13.5 : 15,
                                letterSpacing: -0.3,
                                color: AppColors.text,
                              ),
                            ),
                            if (widget.current) ...[
                              _Tag(
                                label: widget.lastEpisode == null
                                    ? 'выбрано'
                                    : 'смотрели · ${widget.lastEpisode} серия',
                                color: AppColors.planned,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          voice.subtitle.toLowerCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 7),
                        _TranslationTags(translation: voice.translation),
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 7,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _Tag(
                              label: widget.source.sourceType,
                              color: AppColors.textMuted,
                            ),
                            Text(
                              '$episodeCount ${_episodesLabel(episodeCount)}',
                              style: TextStyle(
                                fontFamily: AppFonts.body,
                                fontSize: 10.5,
                                color: AppColors.textFaint,
                              ),
                            ),
                            if (voice.participants.isNotEmpty) ...[
                              Text(
                                '·',
                                style: TextStyle(
                                  color: AppColors.textFaint,
                                  fontSize: 10.5,
                                ),
                              ),
                              Text(
                                voice.participants.take(3).join(', '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppFonts.body,
                                  fontSize: 10.5,
                                  color: AppColors.textFaint,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedSlide(
                    offset: _hovered ? const Offset(0.16, 0) : Offset.zero,
                    duration: const Duration(milliseconds: 170),
                    curve: Curves.easeOutCubic,
                    child: AppIcon(
                      AppIcons.caretRight,
                      size: 20,
                      color: _hovered || widget.current
                          ? AppColors.textSoft
                          : AppColors.textFaint,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _episodesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'серия';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'серии';
    }
    return 'серий';
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontWeight: FontWeight.w500,
          fontSize: 9,
          letterSpacing: 0.1,
          color: color,
        ),
      ),
    );
  }
}

class _TranslationTags extends StatelessWidget {
  const _TranslationTags({required this.translation});

  final TranslationInfo translation;

  @override
  Widget build(BuildContext context) {
    final tags = <Widget>[
      if (translation.audioLanguage != MediaLanguage.unknown)
        _Tag(
          label: 'аудио · ${translation.audioLanguage.label}',
          color: AppColors.textSoft,
        ),
      _Tag(
        label:
            translation.kind == TranslationKind.subtitles &&
                translation.subtitleLanguage != MediaLanguage.unknown
            ? 'субтитры · ${translation.subtitleLanguage.label}'
            : translation.kind.label,
        color: AppColors.textMuted,
      ),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: tags,
    );
  }
}
