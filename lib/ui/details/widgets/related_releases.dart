import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/theme/app_theme.dart' show AppFonts;
import 'package:anishka/ui/core/widgets/anime_card.dart';
import 'package:anishka/ui/core/widgets/anime_skeleton.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

/// Related releases rail.
///
/// Plain typographic section: no card wrapper, no arrow buttons. The rail is a
/// real scrollable, so it can be dragged with a mouse as well as a finger
/// (see [AppScrollBehavior]). "смотреть все" is always visible and opens the
/// full page.
class RelatedReleases extends StatelessWidget {
  const RelatedReleases({
    super.key,
    required this.items,
    required this.onOpen,
    required this.onViewAll,
    required this.compact,
    this.shikimoriId,
    this.title,
    this.loading = false,
  });

  final List<ShikimoriAnime> items;
  final void Function(ShikimoriAnime anime) onOpen;
  final VoidCallback onViewAll;
  final bool compact;
  final int? shikimoriId;
  final String? title;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final hasItems = items.isNotEmpty;
    final hasRelationTypes = items.any((anime) => anime.relationType != null);
    final cardWidth = compact ? 138.0 : 156.0;
    final railHeight = animeCardExtent(context, cardWidth, dense: true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                'связанные релизы',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w500,
                  fontSize: compact ? 14 : 16,
                  letterSpacing: -0.4,
                  color: AppColors.text,
                ),
              ),
            ),
            if (hasItems && !loading) ...[
              const SizedBox(width: 12),
              Material(
                color: Colors.transparent,
                child: AppInkWell(
                  onTap: onViewAll,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'смотреть все',
                            maxLines: 1,
                            style: TextStyle(
                              fontFamily: AppFonts.body,
                              fontWeight: FontWeight.w500,
                              fontSize: compact ? 11.5 : 12,
                              color: AppColors.textSoft,
                            ),
                          ),
                          const SizedBox(width: 5),
                          AppIcon(
                            AppIcons.arrowRight,
                            size: 13,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(
          loading
              ? 'загружаем связанные релизы...'
              : hasItems
              ? '${releasesLabel(items.length)} · ${hasRelationTypes ? 'с типами связей' : 'по франшизе'}'
              : 'в каталоге shikimori нет связанных релизов для этого тайтла.',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 11,
            color: AppColors.textMuted,
          ),
        ),
        SizedBox(height: compact ? 14 : 20),
        if (loading)
          SkeletonRail(
            height: railHeight,
            itemWidth: cardWidth,
            spacing: compact ? 10 : 14,
            itemBuilder: (context, index) =>
                const AnimeCardSkeleton(dense: true),
          )
        else if (!hasItems)
          Text(
            'в каталоге shikimori нет связанных релизов для этого тайтла.',
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 12.5,
              height: 1.5,
              color: AppColors.textMuted,
            ),
          )
        else
          SizedBox(
            height: railHeight,
            child: AppWheelScroll(
              axis: Axis.horizontal,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                clipBehavior: Clip.hardEdge,
                itemCount: items.length,
                separatorBuilder: (context, index) =>
                    SizedBox(width: compact ? 10 : 14),
                itemBuilder: (context, index) {
                  final anime = items[index];
                  return SizedBox(
                    width: cardWidth,
                    child: AnimeCard(
                      anime: anime,
                      dense: true,
                      onTap: () => onOpen(anime),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
