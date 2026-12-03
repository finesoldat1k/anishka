import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:material_ui/material_ui.dart';

class PlaybackSettingsFooter extends StatelessWidget {
  const PlaybackSettingsFooter({
    super.key,
    required this.onReset,
    this.label = 'сбросить настройки плеера',
  });
  final VoidCallback onReset;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('playback-settings-footer'),
    children: [
      Expanded(
        child: Text(
          'настройки сохраняются автоматически',
          style: preferenceHintStyle,
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              FocusScope.of(context).unfocus();
              onReset();
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            ),
            icon: AppIcon(
              AppIcons.arrowCounterClockwise,
              size: 15,
              color: AppColors.textMuted,
            ),
            label: Text(
              label,
              textAlign: TextAlign.right,
              style: preferenceHintStyle,
            ),
          ),
        ),
      ),
    ],
  );
}
