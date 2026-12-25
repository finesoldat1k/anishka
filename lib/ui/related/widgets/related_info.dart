import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/skeleton.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class RelatedInfo extends StatelessWidget {
  const RelatedInfo({
    super.key,
    required this.anime,
    required this.compact,
    required this.description,
    required this.loading,
  });

  final AnimeCardAdapter anime;
  final bool compact;
  final String? description;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final year = anime.year;
    final episodeCount = anime.episodeCount;
    final score = anime.score;
    final statusLabel = anime.statusLabel;
    final relationLabel = anime.relationLabel;
    final descriptionSnippet = description;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          anime.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontWeight: FontWeight.w500,
            fontSize: compact ? 13.5 : 15,
            height: 1.25,
            letterSpacing: -0.25,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (score != null && score > 0) ...[
              AppIcon(AppIcons.star, size: 13, color: AppColors.gold),
              const SizedBox(width: 3),
              Text(
                formatScore(score),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Text(
                [
                  ?relationLabel,
                  if (year != null) '$year',
                  if (episodeCount != null && episodeCount > 0)
                    '$episodeCount сер.',
                  if (statusLabel.isNotEmpty) statusLabel,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
        if (loading) ...[
          const SizedBox(height: 8),
          const SkeletonRegion(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonLine(height: 9),
                SizedBox(height: 6),
                SkeletonLine(fraction: 0.88, height: 9),
                SizedBox(height: 6),
                SkeletonLine(fraction: 0.6, height: 9),
              ],
            ),
          ),
        ] else if (descriptionSnippet != null) ...[
          const SizedBox(height: 8),
          Text(
            descriptionSnippet,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: compact ? 11.5 : 12.5,
              height: 1.5,
              color: AppColors.textSoft.withValues(alpha: 0.85),
            ),
          ),
        ],
      ],
    );
  }
}
