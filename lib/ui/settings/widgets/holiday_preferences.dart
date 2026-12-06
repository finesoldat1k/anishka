import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class HolidayPreferences extends StatelessWidget {
  const HolidayPreferences({
    super.key,
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => PreferenceCard(
    title: 'новогоднее настроение',
    subtitle: 'снег и тёплые праздничные огни',
    icon: AppIcons.sparkle,
    child: AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: enabled
            ? AppColors.planned.withValues(alpha: 0.07)
            : AppColors.backgroundLift,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled
              ? AppColors.planned.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('holiday-decorations-tile'),
          onTap: () => onChanged(!enabled),
          canRequestFocus: false,
          excludeFromSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'праздничное оформление',
                          style: TextStyle(
                            fontFamily: AppFonts.body,
                            fontSize: 13.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: enabled
                                ? AppColors.text
                                : AppColors.textSoft,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          enabled
                              ? 'включено · снег и мерцание огней'
                              : 'выключено · снег и гирлянда',
                          style: preferenceHintStyle,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Switch(
                    key: const ValueKey('holiday-decorations-switch'),
                    value: enabled,
                    thumbColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? AppColors.planned
                          : AppColors.textMuted,
                    ),
                    trackColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? AppColors.planned.withValues(alpha: 0.18)
                          : AppColors.background,
                    ),
                    trackOutlineColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? AppColors.planned.withValues(alpha: 0.5)
                          : AppColors.borderStrong,
                    ),
                    trackOutlineWidth: const WidgetStatePropertyAll(1),
                    thumbIcon: WidgetStateProperty.resolveWith(
                      (states) => Icon(
                        states.contains(WidgetState.selected)
                            ? AppIcons.check
                            : AppIcons.x,
                        size: 12,
                        color: AppColors.background,
                      ),
                    ),
                    onChanged: onChanged,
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
