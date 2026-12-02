import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../icons/app_icons.dart';
import 'app_ink_well.dart';

/// A whole card is a single accessible choice, including its description.
class SelectionCard extends StatelessWidget {
  static final TextStyle titleStyle = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: AppColors.text,
  );
  static final TextStyle subtitleStyle = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 11.5,
    height: 1.4,
    color: AppColors.textMuted,
  );

  const SelectionCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    enabled: enabled,
    child: Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: selected
            ? Color.alphaBlend(
                AppColors.planned.withValues(alpha: 0.1),
                AppColors.surface,
              )
            : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? AppColors.planned : AppColors.border,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: AppInkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (icon != null) ...[
                    AppIcon(
                      icon,
                      size: 22,
                      color: selected ? AppColors.planned : AppColors.textMuted,
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: titleStyle),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(subtitle!, style: subtitleStyle),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AppIcon(
                    selected ? AppIcons.checkCircle : AppIcons.circle,
                    size: 21,
                    color: selected ? AppColors.planned : AppColors.textFaint,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
