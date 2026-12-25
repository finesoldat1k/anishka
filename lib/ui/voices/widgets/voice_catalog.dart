import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_refresh.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/source_note.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/voices/view_models/voiceover_view_model.dart';
import 'package:anishka/ui/voices/widgets/voice_catalog_header.dart';
import 'package:anishka/ui/voices/widgets/voice_libraries.dart';
import 'package:anishka/ui/voices/widgets/voice_option_tile.dart';
import 'package:anishka/ui/voices/widgets/voiceover_filters.dart';
import 'package:anishka/ui/voices/widgets/voices_skeleton.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

/// Wide windows keep the controls in place. Small screens reserve one row
/// for navigation and search, and scroll everything else together.
class VoiceCatalog extends StatefulWidget {
  const VoiceCatalog({
    super.key,
    required this.model,
    required this.searchController,
    required this.searchFocus,
    required this.onOpenVoice,
  });

  final VoiceoverViewModel model;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final ValueChanged<AnimeSource> onOpenVoice;

  @override
  State<VoiceCatalog> createState() => _VoiceCatalogState();
}

class _VoiceCatalogState extends State<VoiceCatalog> {
  final _scroll = AppWheelScrollController();
  final _searchKey = GlobalKey();
  final _controlsKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildCatalog);

  Widget _buildCatalog(BuildContext context, BoxConstraints bounds) {
    final model = widget.model;
    final anime = model.anime;
    final catalog = model.catalog;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      2.0,
    );
    final wide =
        bounds.maxWidth >= 970 * scale && bounds.maxHeight >= 580 * scale;
    final gutter = pageGutter(bounds.maxWidth, maxWidth: 1184);
    final empty = catalog.sourceCount == 0;
    final header = VoiceCatalogHeader(
      title: anime?.displayTitle ?? 'выбор озвучки',
      posterUrl: anime?.posterUrl,
      backdropUrl: anime?.shikimoriAnime.stillUrl,
      gutter: gutter,
      catalog: catalog,
      loading: model.loading && anime == null,
      compact: !wide,
    );

    void showFirst() {
      if (!_scroll.hasClients) return;
      if (wide) {
        _scroll.jumpTo(0);
      } else if (_controlsKey.currentContext case final controls?) {
        // A search from further down the list should reveal the matches
        // without bringing the poster back above the keyboard.
        Scrollable.ensureVisible(
          controls,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    }

    final failures = model.failures;
    Future<void> refresh() => model.load(
      refresh: anime?.sourceFailures.isNotEmpty != true || empty,
    );
    final search = VoiceSearchBar(
      key: _searchKey,
      catalog: catalog,
      searchController: widget.searchController,
      focusNode: widget.searchFocus,
      onSearch: (text) {
        model.setQuery(text);
        showFirst();
      },
      onLanguage: (language) {
        model.setLanguage(language);
        showFirst();
      },
    );
    final libraries = VoiceLibraries(
      catalog: catalog,
      compact: !wide,
      loading: model.loading,
      failures: failures,
      onRefresh: refresh,
      onChanged: (id) {
        model.setLibrary(id);
        showFirst();
      },
    );
    final controls = Column(
      key: _controlsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!wide) ...[libraries, const SizedBox(height: 12)],
        if (wide && model.loading && empty) const TranslationFiltersSkeleton(),
        if (wide && !empty) ...[search, const SizedBox(height: 16)],
        if (!empty)
          SizedBox(
            height: 2,
            child: model.loading
                ? const LinearProgressIndicator(
                    semanticsLabel: 'ищем остальные переводы',
                  )
                : const Divider(),
          ),
      ],
    );

    Widget results() => AppRefresh(
      onRefresh: refresh,
      child: CustomScrollView(
        key: PageStorageKey('voices-${model.animeId}-$wide'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          if (!wide && MediaQuery.viewInsetsOf(context).bottom == 0)
            SliverToBoxAdapter(child: header),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 0 : gutter),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (!wide) SliverToBoxAdapter(child: controls),
                if (model.loading && empty)
                  SliverSkeletonList(
                    itemExtent: 76 * scale,
                    itemBuilder: (context, index) =>
                        VoiceTileSkeleton(compact: !wide),
                  )
                else if (empty && failures.isNotEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: AppIcons.cloudSlash,
                      title: 'не удалось загрузить переводы',
                      message: 'причины указаны в разделе «недоступно». повторите поиск кнопкой рядом с заголовком «источники».',
                      compact: true,
                    ),
                  )
                else if (empty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: AppIcons.waveform,
                      title: 'переводы пока не найдены',
                      message: 'для этого аниме пока нет доступных серий. попробуйте обновить страницу позже.',
                      compact: true,
                    ),
                  )
                else if (catalog.choices.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyState(
                      icon: AppIcons.magnifyingGlassMinus,
                      title: 'ничего не найдено',
                      message: 'попробуйте другой запрос, язык или источник.',
                      compact: true,
                    ),
                  )
                else ...[
                  SliverList.separated(
                    itemCount: catalog.choices.length,
                    separatorBuilder: (_, _) =>
                        Divider(indent: 70, color: AppColors.border),
                    itemBuilder: (_, index) {
                      final choice = catalog.choices[index];
                      final source = choice.source;
                      return VoiceOptionTile(
                        key: ValueKey(
                          'voice-${source.sourceType}-${source.voiceover.id}',
                        ),
                        choice: choice,
                        onOpen: widget.onOpenVoice,
                      );
                    },
                  ),
                  const SliverToBoxAdapter(
                    child: SafeArea(top: false, child: SourceNote()),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (!wide) {
      return Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              gutter < 76 ? 76 : gutter,
              12,
              gutter,
              10,
            ),
            child: !empty
                ? search
                : model.loading
                ? const SkeletonBox(height: 48, borderRadius: 14)
                : const SizedBox(height: 48),
          ),
          Expanded(child: results()),
        ],
      );
    }
    return Column(
      children: [
        header,
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 248 * scale,
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.only(bottom: 24),
                    child: libraries,
                  ),
                ),
                SizedBox(width: bounds.maxWidth > 1100 ? 42 : 24),
                Expanded(
                  child: Column(
                    children: [
                      controls,
                      Expanded(child: results()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
