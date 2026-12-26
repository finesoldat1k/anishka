import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// A settings navigation row shared by the sidebar, setup and its review.
class PreferenceNavigationTile extends StatelessWidget {
  const PreferenceNavigationTile({
    super.key,
    required this.title,
    required this.leading,
    required this.onPressed,
    this.subtitle,
    this.selected = false,
    this.trailing,
    this.emphasized = false,
    this.verticalPadding = 13,
  });

  final String title;
  final String? subtitle;
  final Widget leading;
  final VoidCallback? onPressed;
  final bool selected;
  final Widget? trailing;
  final bool emphasized;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) => Material(
    color: selected
        ? AppColors.planned.withValues(alpha: .1)
        : Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(
        color: selected
            ? AppColors.planned.withValues(alpha: .18)
            : Colors.transparent,
      ),
    ),
    child: AppInkWell(
      selected: selected,
      borderRadius: BorderRadius.circular(14),
      onTap: onPressed,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: verticalPadding,
        ),
        child: Row(
          children: [
            IconTheme(
              data: IconThemeData(
                size: 19,
                color: selected ? AppColors.planned : AppColors.textMuted,
              ),
              child: leading,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: selected || emphasized
                          ? AppColors.text
                          : AppColors.textMuted,
                      fontSize: 13,
                      fontWeight: selected || emphasized
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(subtitle!, style: preferenceHintStyle),
                  ],
                ],
              ),
            ),
            if (trailing != null || selected) ...[
              const SizedBox(width: 8),
              trailing ??
                  AppIcon(
                    AppIcons.caretRight,
                    size: 14,
                    color: AppColors.planned,
                  ),
            ],
          ],
        ),
      ),
    ),
  );
}
