import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/catalog_search_header.dart';
import 'package:material_ui/material_ui.dart';

/// Compact home header: search and application settings.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.onSearchTap,
    required this.onAboutTap,
    this.compact = false,
  });

  final VoidCallback onSearchTap;
  final VoidCallback onAboutTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return CatalogSearchHeader(
      field: Tooltip(
        message: 'открыть поиск',
        child: Material(
          color: Colors.transparent,
          child: AppInkWell(
            onTap: onSearchTap,
            borderRadius: BorderRadius.circular(16),
            child: SearchFieldSurface(
              child: Text(
                'поиск аниме',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SearchFieldSurface.textStyle.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
      action: Tooltip(
        message: 'настройки',
        child: Material(
          color: AppColors.surface.withValues(alpha: 0.74),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.border),
          ),
          child: AppInkWell(
            label: 'настройки',
            onTap: onAboutTap,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 48,
              height: 48,
              child: AppIcon(
                AppIcons.gear,
                size: 20,
                color: AppColors.textSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
