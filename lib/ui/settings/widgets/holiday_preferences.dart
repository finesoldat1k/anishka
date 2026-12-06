import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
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
    subtitle: 'падающий снег и мерцающая гирлянда',
    icon: AppIcons.sparkle,
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF77DDB2).withValues(alpha: 0.1),
            const Color(0xFFFFCB70).withValues(alpha: 0.05),
          ],
        ),
        border: Border.all(color: AppColors.border),
      ),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('праздничное оформление'),
                  const SizedBox(height: 5),
                  Text(
                    'уютный свет и лёгкие снежинки. во время просмотра украшения скрываются.',
                    style: preferenceHintStyle,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(
              key: const ValueKey('holiday-decorations-switch'),
              value: enabled,
              activeTrackColor: AppColors.planned,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    ),
  );
}
