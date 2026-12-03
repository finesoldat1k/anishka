import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

TextStyle get preferenceHintStyle => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 12,
  height: 1.5,
  color: AppColors.textMuted,
);

TextStyle get preferenceValueStyle => TextStyle(
  fontFamily: AppFonts.display,
  fontSize: 28,
  height: 1.2,
  fontWeight: FontWeight.w500,
  color: AppColors.text,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Shared presentation for settings on the settings page and inside the player.
class PreferenceCard extends StatelessWidget {
  const PreferenceCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 900 ? 20 : 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PreferenceIcon(icon: icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 14.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!, style: preferenceHintStyle),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
        const SizedBox(height: 20),
        child,
      ],
    ),
  );
}

class PreferenceIcon extends StatelessWidget {
  const PreferenceIcon({super.key, required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: AppColors.backgroundLift,
      borderRadius: BorderRadius.circular(11),
    ),
    child: AppIcon(icon, size: 18, color: AppColors.textSoft),
  );
}

/// A label and its control share one row when there is room, and stack on touch
/// screens or with larger text. Used for related settings within one card.
class PreferenceSettingRow extends StatelessWidget {
  const PreferenceSettingRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final label = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: AppColors.textSoft,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 5),
          Text(subtitle, style: preferenceHintStyle),
        ],
      );
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (constraints.maxWidth < 650 * scale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [label, const SizedBox(height: 12), child],
        );
      }
      return Row(
        children: [
          Expanded(flex: 4, child: label),
          const SizedBox(width: 24),
          Expanded(
            flex: 6,
            child: Align(alignment: Alignment.centerRight, child: child),
          ),
        ],
      );
    },
  );
}

class PreferenceChip extends StatelessWidget {
  const PreferenceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
    this.leading,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final IconData? icon;
  final Widget? leading;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: leading == null
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading!,
              const SizedBox(width: 8),
              Flexible(child: Text(label)),
            ],
          ),
    avatar: icon == null
        ? null
        : AppIcon(
            icon,
            size: 16,
            color: selected ? AppColors.planned : AppColors.textMuted,
          ),
    selected: selected,
    onSelected: (_) => onPressed(),
    showCheckmark: false,
    selectedColor: AppColors.planned.withValues(alpha: 0.12),
    backgroundColor: AppColors.backgroundLift,
    side: BorderSide(
      color: selected
          ? AppColors.planned.withValues(alpha: .45)
          : AppColors.border,
    ),
    labelStyle: TextStyle(
      fontFamily: AppFonts.body,
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      color: selected ? AppColors.planned : AppColors.textSoft,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    padding: padding,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
}
