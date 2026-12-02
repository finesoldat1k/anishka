import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

import '../icons/app_icons.dart';

final TextStyle preferenceHintStyle = TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 11.5,
  height: 1.45,
  color: AppColors.textMuted,
);

final TextStyle preferenceValueStyle = TextStyle(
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
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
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
                      fontSize: 13,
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
        const SizedBox(height: 18),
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
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.planned.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    ),
    child: AppIcon(icon, size: 20, color: AppColors.planned),
  );
}

class PreferenceChip extends StatelessWidget {
  const PreferenceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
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
    selectedColor: AppColors.planned.withValues(alpha: 0.16),
    backgroundColor: AppColors.backgroundLift,
    side: BorderSide(
      color: selected ? AppColors.planned : AppColors.borderStrong,
    ),
    labelStyle: TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: selected ? AppColors.text : AppColors.textSoft,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
}
