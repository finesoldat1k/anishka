import 'package:anishka/data/storage/search_store.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_image.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';

class SearchVisitedCard extends StatelessWidget {
  const SearchVisitedCard({
    super.key,
    required this.anime,
    required this.onTap,
  });

  final VisitedAnime anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (anime.posterUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AppImage(
                  url: anime.posterUrl!,
                  width: 100,
                  height: 150,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 100,
                height: 150,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: AppIcon(AppIcons.filmStrip, color: AppColors.textMuted),
              ),
            const SizedBox(height: 6),
            Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w500,
                fontSize: 11,
                color: AppColors.text,
              ),
            ),
            if (anime.year != null) ...[
              const SizedBox(height: 2),
              Text(
                '${anime.year}',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 10,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
