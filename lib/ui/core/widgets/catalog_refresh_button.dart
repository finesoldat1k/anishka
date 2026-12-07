import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:material_ui/material_ui.dart';

/// Catalog refresh action with a stable size while its request is running.
class CatalogRefreshButton extends StatelessWidget {
  const CatalogRefreshButton({
    super.key,
    required this.busy,
    required this.onRefresh,
    this.tooltip = 'обновить',
  });

  final bool busy;
  final VoidCallback onRefresh;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: AppColors.surface.withValues(alpha: 0.8),
      shape: CircleBorder(side: BorderSide(color: AppColors.border)),
      child: AppInkWell(
        label: tooltip,
        customBorder: const CircleBorder(),
        onTap: busy ? null : onRefresh,
        child: SizedBox.square(
          dimension: 48,
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const AppIcon(AppIcons.arrowClockwise, size: 18),
        ),
      ),
    ),
  );
}
