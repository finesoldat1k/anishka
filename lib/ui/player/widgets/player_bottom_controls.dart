import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/widgets/player_buttons.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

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
