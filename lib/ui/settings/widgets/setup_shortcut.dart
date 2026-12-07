import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/app_ink_well.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

/// Reopens the optional basic setup without changing existing preferences.
class SetupShortcut extends StatelessWidget {
  const SetupShortcut({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: AppColors.border),
    ),
    child: AppInkWell(
      key: const ValueKey('open-basic-setup'),
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const PreferenceIcon(icon: AppIcons.gear),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'базовая настройка',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'оформление, каталог и предпочтения просмотра',
                    style: preferenceHintStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            AppIcon(AppIcons.arrowRight, size: 20, color: AppColors.textMuted),
          ],
        ),
      ),
    ),
  );
}
