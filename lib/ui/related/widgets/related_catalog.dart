import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/ui/core/widgets/state_views.dart';
import 'package:anishka/ui/core/widgets/subpage_header.dart';
import 'package:anishka/ui/related/widgets/related_card.dart';
import 'package:anishka/utils/format.dart';
import 'package:anishka/utils/layout.dart';
import 'package:material_ui/material_ui.dart';

class RelatedCatalog extends StatelessWidget {
  const RelatedCatalog({
    super.key,
    required this.animeId,
    required this.title,
    required this.items,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onOpen,
    required this.descriptionFor,
    required this.descriptionLoadingFor,
    required this.onLoadDescription,
  });

  final int? animeId;
  final String? title;
  final List<ShikimoriAnime> items;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final ValueChanged<ShikimoriAnime> onOpen;
  final String? Function(ShikimoriAnime anime) descriptionFor;
  final bool Function(ShikimoriAnime anime) descriptionLoadingFor;
  final ValueChanged<ShikimoriAnime> onLoadDescription;

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;
    final gutter = pageGutter(width, maxWidth: 1180);

    return CustomScrollView(
      key: PageStorageKey('related-$animeId'),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: loading && title == null
                  ? SubpageHeaderSkeleton(compact: compact, leading: false)
                  : SubpageHeader(
                      eyebrow: 'франшиза',
                      title: title ?? 'связанные релизы',
                      subtitle: items.isNotEmpty
                          ? '${releasesLabel(items.length)} · вся история по порядку'
                          : 'связанные релизы',
                      compact: compact,
                    ),
            ),
          ),
        ),
        if (error != null)
          SliverToBoxAdapter(
            child: ErrorState(message: error!, compact: true, onRetry: onRetry),
          )
        else if (loading && items.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 0),
            sliver: SliverSkeletonList(
              itemExtent:
                  (compact ? 176 : 206) *
                  (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
                    1.0,
                    double.infinity,
                  ),
              spacing: 16,
              itemBuilder: (context, index) => SkeletonRow(
                posterWidth: compact ? 100 : 120,
                description: true,
              ),
            ),
          )
        else if (items.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: AppIcons.linkBreak,
              title: 'связей нет',
              message:
                  'в каталоге shikimori пока нет связанных релизов '
                  'для этого тайтла.',
              compact: true,
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              24,
              gutter,
              28 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (context, index) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final anime = items[index];
                return RelatedCard(
                  key: ValueKey(anime.id),
                  anime: anime,
                  onTap: () => onOpen(anime),
                  compact: compact,
                  description: descriptionFor(anime),
                  descriptionLoading: descriptionLoadingFor(anime),
                  onLoadDescription: () => onLoadDescription(anime),
                );
              },
            ),
          ),
      ],
    );
  }
}
