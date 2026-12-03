import 'package:anishka/data/models/shikimori_anime.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class DetailsHeading extends StatelessWidget {
  const DetailsHeading({
    super.key,
    required this.details,
    required this.compact,
  });

  final ShikimoriAnimeDetails details;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final english = details.englishTitle;
    final status = details.statusLabel;
    final kind = details.kindLabel;
    final score = details.scoreValue;
    final episodes = details.episodeCount;
    final ageRating = details.rating;
    final meta = <String>[
      details.year?.toString() ?? '',
      if (kind.isNotEmpty) kind,
      if (episodes > 0) episodesLabel(episodes),
      if (score != null) formatScore(score),
      if (ageRating != null && ageRating.isNotEmpty) ageRating,
    ].where((value) => value.isNotEmpty).join('  ·  ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status.isNotEmpty || kind.isNotEmpty)
          _StatusLine(status: status, kind: kind, ongoing: details.isOngoing),
        SizedBox(height: compact ? 8 : 12),
        Text(
          details.displayTitle,
          maxLines: compact ? 4 : 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.display,
            fontWeight: FontWeight.w700,
            fontSize: compact ? 23 : 40,
            height: 1.12,
            letterSpacing: compact ? -0.7 : -1.5,
            color: Colors.white,
            shadows: const [
              Shadow(
                color: Color(0xB3000000),
                blurRadius: 28,
                offset: Offset(0, 4),
              ),
            ],
          ),
        ),
        if (english != null && english.isNotEmpty) ...[
          const SizedBox(height: 7),
          Text(
            english,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: compact ? 11 : 12.5,
              color: AppColors.textSoft.withValues(alpha: 0.78),
            ),
          ),
        ],
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            meta.toLowerCase(),
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontWeight: FontWeight.w500,
              fontSize: compact ? 11 : 12,
              color: AppColors.textSoft.withValues(alpha: 0.88),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.status,
    required this.kind,
    required this.ongoing,
  });

  final String status;
  final String kind;
  final bool ongoing;

  @override
  Widget build(BuildContext context) {
    final tone = ongoing ? AppColors.watching : AppColors.completed;
    final parts = [status, kind]
        .where((value) => value.trim().isNotEmpty)
        .map((value) => value.toLowerCase())
        .join('  ·  ');
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tone,
            boxShadow: [
              BoxShadow(
                color: tone.withValues(alpha: 0.55),
                blurRadius: 9,
                spreadRadius: 1,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            parts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontWeight: FontWeight.w600,
              fontSize: 10,
              letterSpacing: 1.5,
              color: AppColors.textSoft.withValues(alpha: 0.9),
            ),
          ),
        ),
      ],
    );
  }
}
