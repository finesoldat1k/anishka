import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

/// A common size and baseline for every secondary player action.
class PlayerControlButton extends StatelessWidget {
  const PlayerControlButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.label,
    this.active = false,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? label;
  final bool active;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.symmetric(
          horizontal: label == null ? 12 : 14,
          vertical: 12,
        ),
        foregroundColor: active ? Colors.white : AppColors.textSoft,
        disabledForegroundColor: AppColors.textFaint,
        backgroundColor: active
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        alignment: Alignment.center,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) AppIcon(icon, size: 21),
          if (icon != null && label != null) const SizedBox(width: 8),
          if (label != null)
            Text(
              label!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.2,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    ),
  );
}

class PlayerPlayButton extends StatelessWidget {
  const PlayerPlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    this.big = false,
    this.completed = false,
  });
  final bool playing;
  final VoidCallback onPressed;
  final bool big;
  final bool completed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: completed
        ? 'пересмотреть'
        : playing
        ? 'пауза'
        : 'воспроизвести',
    onPressed: onPressed,
    style: IconButton.styleFrom(
      fixedSize: Size.square(big ? 76 : 52),
      backgroundColor: AppColors.text,
      foregroundColor: AppColors.background,
      padding: EdgeInsets.zero,
      alignment: Alignment.center,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(big ? 26 : 18),
      ),
    ),
    icon: Transform.translate(
      offset: Offset(playing || completed ? 0 : 1, 0),
      child: AppIcon(
        completed
            ? AppIcons.arrowCounterClockwise
            : playing
            ? AppIcons.pause
            : AppIcons.play,
        size: big ? 34 : 25,
      ),
    ),
  );
}
