import 'package:material_ui/material_ui.dart';

import '../../core/models/voiceover.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../ui/icons/app_icons.dart';
import '../../ui/widgets/voice_avatar.dart';

/// Studio identity stays identical in direct and embedded player headers.
class PlayerVoiceLabel extends StatelessWidget {
  const PlayerVoiceLabel({
    super.key,
    required this.label,
    required this.voice,
    this.color,
  });

  final String label;
  final VoiceoverInfo? voice;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (voice case final current?) ...[
        VoiceAvatar(
          title: current.title,
          source: current.source,
          logoUrl: current.logoUrl,
          size: 22,
          radius: 6,
        ),
        const SizedBox(width: 6),
      ],
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 11,
            color: color ?? Theme.of(context).textTheme.bodyMedium?.color,
          ),
        ),
      ),
    ],
  );
}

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

class PlayerBottomControls extends StatelessWidget {
  const PlayerBottomControls({
    super.key,
    required this.seekBar,
    required this.playing,
    required this.volume,
    required this.rate,
    required this.skipDuration,
    required this.onPlay,
    required this.onPrevious,
    required this.onNext,
    required this.onSeekBack,
    required this.onSeekForward,
    required this.onSkip,
    required this.onVolume,
    required this.onMute,
    required this.onSpeed,
    this.onFullscreen,
    this.immersive = false,
    this.completed = false,
    this.completionAction,
  });

  final Widget seekBar;
  final bool playing;
  final double volume;
  final double rate;
  final Duration skipDuration;
  final VoidCallback onPlay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onSeekBack;
  final VoidCallback onSeekForward;
  final VoidCallback onSkip;
  final ValueChanged<double> onVolume;
  final VoidCallback onMute;
  final VoidCallback onSpeed;
  final VoidCallback? onFullscreen;
  final bool immersive;
  final bool completed;
  final Widget? completionAction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = constraints.maxWidth < 800 * textScale;
      final transport = Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PlayerControlButton(
            tooltip: 'предыдущая серия',
            icon: AppIcons.skipBack,
            onPressed: onPrevious,
          ),
          const SizedBox(width: 4),
          PlayerControlButton(
            tooltip: 'назад 10 секунд',
            icon: AppIcons.clockCounterClockwise,
            onPressed: onSeekBack,
          ),
          const SizedBox(width: 8),
          PlayerPlayButton(
            playing: playing,
            completed: completed,
            onPressed: onPlay,
          ),
          const SizedBox(width: 8),
          PlayerControlButton(
            tooltip: 'вперёд 10 секунд',
            icon: AppIcons.clockClockwise,
            onPressed: onSeekForward,
          ),
          const SizedBox(width: 4),
          PlayerControlButton(
            tooltip: 'следующая серия',
            icon: AppIcons.skipForward,
            onPressed: onNext,
          ),
        ],
      );
      final sound = PlayerControlButton(
        tooltip: volume == 0 ? 'включить звук' : 'выключить звук',
        icon: volume == 0 ? AppIcons.speakerSlash : AppIcons.speakerHigh,
        onPressed: onMute,
      );
      final skip = PlayerControlButton(
        key: const ValueKey('player-fixed-skip'),
        tooltip: 'пропустить заставку · +${formatDuration(skipDuration)}',
        icon: Icons.fast_forward_rounded,
        label: '+${formatDuration(skipDuration)}',
        onPressed: onSkip,
      );
      final speed = PlayerControlButton(
        tooltip: 'скорость',
        label:
            '${rate.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}×',
        onPressed: onSpeed,
      );
      final fullscreen = onFullscreen == null
          ? null
          : PlayerControlButton(
              tooltip: immersive ? 'выйти из полного экрана' : 'полный экран',
              icon: immersive ? AppIcons.cornersIn : AppIcons.cornersOut,
              onPressed: onFullscreen,
            );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (completionAction != null) ...[
            Align(alignment: Alignment.centerRight, child: completionAction),
            const SizedBox(height: 12),
          ],
          seekBar,
          const SizedBox(height: 8),
          if (compact) ...[
            transport,
            const SizedBox(height: 8),
            // Wrap also handles large accessibility text in a portrait window.
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [sound, skip, speed, ?fullscreen],
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      sound,
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 116),
                          child: Slider(
                            value: volume.clamp(0, 100),
                            max: 100,
                            onChanged: onVolume,
                          ),
                        ),
                      ),
                      Text(
                        '${volume.round()}%',
                        style: TextStyle(
                          fontFamily: AppFonts.body,
                          fontSize: 11,
                          color: AppColors.textMuted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                transport,
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      skip,
                      const SizedBox(width: 8),
                      speed,
                      if (fullscreen != null) ...[
                        const SizedBox(width: 8),
                        fullscreen,
                      ],
                    ],
                  ),
                ),
              ],
            ),
        ],
      );
    },
  );
}

/// The end-of-episode action lives above the timeline, in the bottom panel.
class PlayerCompletionAction extends StatelessWidget {
  const PlayerCompletionAction({
    super.key,
    required this.hasNext,
    required this.onPressed,
    this.progress = 1,
    this.label,
  });

  final bool hasNext;
  final VoidCallback onPressed;
  final double progress;
  final String? label;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: FilledButton(
      key: const ValueKey('player-completion-action'),
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: EdgeInsets.zero,
        foregroundColor: AppColors.text,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0, 1),
                  heightFactor: 1,
                  child: ColoredBox(
                    color: AppColors.planned.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(
                    hasNext ? AppIcons.play : AppIcons.checkCircle,
                    size: 20,
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      label ??
                          (hasNext ? 'смотреть далее' : 'вы досмотрели аниме'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
