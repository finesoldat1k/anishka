import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../icons/app_icons.dart';
import 'preference_card.dart';

class PlaybackSettingsFooter extends StatelessWidget {
  const PlaybackSettingsFooter({super.key, required this.onReset});
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('playback-settings-footer'),
    children: [
      const Expanded(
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
            icon: const AppIcon(
              AppIcons.arrowCounterClockwise,
              size: 15,
              color: AppColors.textMuted,
            ),
            label: const Text(
              'сбросить настройки плеера',
              textAlign: TextAlign.right,
              style: preferenceHintStyle,
            ),
          ),
        ),
      ),
    ],
  );
}
