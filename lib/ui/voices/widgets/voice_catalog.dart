import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/data/models/translation.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/source_note.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/voices/models/voice_catalog_data.dart';
import 'package:anishka/ui/voices/widgets/voice_catalog_header.dart';
import 'package:anishka/ui/voices/widgets/voice_source_library_card.dart';
import 'package:anishka/ui/voices/widgets/voiceover_filters.dart';
import 'package:anishka/ui/voices/widgets/voices_skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

/// Scrollable voice catalog; the owning page supplies state and actions.
class VoiceCatalog extends StatelessWidget {
  const VoiceCatalog({
    super.key,
    required this.animeId,
    required this.title,
    required this.posterUrl,
    required this.showHeaderLoading,
    required this.loading,
    required this.error,
    required this.sources,
    required this.filteredSources,
    required this.groups,
    required this.language,
    required this.kind,
    required this.searchController,
    required this.expandedLibraries,
    required this.onLanguageChanged,
    required this.onKindChanged,
    required this.onQueryChanged,
    required this.onResetFilters,
    required this.onRetry,
    required this.onToggleLibrary,
    required this.voiceBuilder,
  });

  final int? animeId;
  final String title;
  final String? posterUrl;
  final bool showHeaderLoading;
  final bool loading;
  final String? error;
  final List<AnimeSource> sources;
  final List<AnimeSource> filteredSources;
  final List<VoiceGroup> groups;
  final MediaLanguage? language;
  final TranslationKind? kind;
  final TextEditingController searchController;
  final Set<String> expandedLibraries;
  final ValueChanged<MediaLanguage?> onLanguageChanged;
  final ValueChanged<TranslationKind?> onKindChanged;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onResetFilters;
  final VoidCallback onRetry;
  final ValueChanged<String> onToggleLibrary;
  final Widget Function(VoiceGroup group, AnimeSource source, bool compact)
  voiceBuilder;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final padding = pagePadding(width);

    return CustomScrollView(
      key: PageStorageKey('voices-$animeId'),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: VoiceCatalogHeader(
            title: title,
            posterUrl: posterUrl,
            sourceCount: sources.length,
            groupCount: groups.length,
            loading: showHeaderLoading,
            compact: compact,
          ),
        ),
        if (loading && sources.isEmpty)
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
                  padding: EdgeInsets.fromLTRB(padding, 18, padding, 0),
                  child: VoiceoverFilters(
                    sources: sources,
                    language: language,
                    kind: kind,
                    onLanguageChanged: onLanguageChanged,
                    onKindChanged: onKindChanged,
                    searchController: searchController,
                    onQueryChanged: onQueryChanged,
                    onReset: onResetFilters,
                  ),
                ),
              ),
            ),
          ),
        if (error != null)
          SliverToBoxAdapter(
            child: ErrorState(message: error!, compact: true, onRetry: onRetry),
          )
        else if (loading && sources.isEmpty)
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
                  (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                    1.0,
                    double.infinity,
                  ),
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
              onAction: onRetry,
              compact: true,
            ),
          )
        else ...[
          if (filteredSources.isEmpty)
            SliverToBoxAdapter(
              child: EmptyState(
                icon: AppIcons.magnifyingGlassMinus,
                title: 'ничего не найдено',
                message: 'попробуйте другой язык, тип перевода или поисковый запрос.',
                actionLabel: 'сбросить фильтры',
                onAction: onResetFilters,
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
                  return VoiceSourceLibraryCard(
                    key: PageStorageKey('voice-library-$animeId-${group.id}'),
                    name: group.name,
                    sources: group.sources,
                    visibleSources: group.visibleSources,
                    expanded: expandedLibraries.contains(group.id),
                    compact: compact,
                    onToggle: () => onToggleLibrary(group.id),
                    itemBuilder: (source) =>
                        voiceBuilder(group, source, compact),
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
    );
  }
}
