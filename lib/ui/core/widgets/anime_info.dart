import 'package:anishka/data/models/anime_card_adapter.dart';
import 'package:anishka/data/storage/library_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/anime_layout.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class AnimeCardInfo extends StatelessWidget {
  const AnimeCardInfo({super.key, required this.anime, required this.metrics});

  final AnimeCardAdapter anime;
  final AnimeCardMetrics metrics;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        height: metrics.titleHeight(context),
        child: Text(
          anime.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontWeight: FontWeight.w500,
            fontSize: metrics.titleSize,
            height: 1.25,
            letterSpacing: -0.2,
            color: AppColors.text,
          ),
        ),
      ),
      const SizedBox(height: 4),
      SizedBox(
        height: metrics.metaHeight(context),
        child: Row(
          children: [
            if (anime.score != null) ...[
              AppIcon(
                AppIcons.star,
                size: metrics.metaSize + 1,
                color: AppColors.gold,
              ),
              const SizedBox(width: 3),
              Text(
                formatScore(anime.score),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: metrics.metaSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                [
                  if (anime.relationLabel != null) anime.relationLabel!,
                  if (anime.year != null) '${anime.year}',
                  if (anime.episodeCount != null) '${anime.episodeCount} сер.',
                  if (anime.score == null && anime.year == null)
                    anime.statusLabel,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: metrics.metaSize,
                  fontWeight: FontWeight.w400,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class AnimeListInfo extends StatelessWidget {
  const AnimeListInfo({
    super.key,
    required this.anime,
    required this.metrics,
    required this.favorite,
    required this.status,
    required this.episode,
  });

  final AnimeCardAdapter anime;
  final AnimeListMetrics metrics;
  final bool favorite;
  final CollectionStatus? status;
  final int? episode;

  @override
  Widget build(BuildContext context) {
    final meta = <String>[
      if (anime.year != null) '${anime.year}',
      if (anime.episodeCount != null && anime.episodeCount! > 0)
        '${anime.episodeCount} сер.',
      if (anime.statusLabel.isNotEmpty) anime.statusLabel,
    ];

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
            fontSize: metrics.titleSize,
            height: 1.2,
            letterSpacing: -0.25,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            if (anime.score != null && anime.score! > 0) ...[
              AppIcon(
                AppIcons.star,
                size: metrics.metaSize + 2,
                color: AppColors.gold,
              ),
              const SizedBox(width: 3),
              Text(
                formatScore(anime.score),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: metrics.metaSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Text(
                meta.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: metrics.metaSize,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            if (favorite)
              Padding(
                padding: EdgeInsets.only(left: 8),
                child: AppIcon(
                  AppIcons.heart,
                  size: 14,
                  color: AppColors.accentBright,
                ),
              ),
          ],
        ),
        if (status != null) ...[
          const SizedBox(height: 8),
          _StatusPill(
            status: status!,
            episode: episode,
            fontSize: metrics.statusSize,
          ),
        ],
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.status,
    this.episode,
    required this.fontSize,
  });

  final CollectionStatus status;
  final int? episode;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      CollectionStatus.planned => AppColors.planned,
      CollectionStatus.watching => AppColors.watching,
      CollectionStatus.completed => AppColors.completed,
    };
    final label = status == CollectionStatus.watching && episode != null
        ? '${status.label} · $episode серия'
        : status.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(
        label.toLowerCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: fontSize,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
