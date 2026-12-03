import 'dart:async';

import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/gradient_button.dart';
import 'package:anishka/ui/player/widgets/player_buttons.dart';
import 'package:material_ui/material_ui.dart';

/// Loading, buffering, and paused states shown over the video surface.
class PlayerStatusOverlay extends StatelessWidget {
  const PlayerStatusOverlay({
    super.key,
    required this.playing,
    required this.buffering,
    required this.recovering,
    required this.completed,
    required this.controlsVisible,
    required this.onPlay,
    required this.onAlternativePlayer,
    required this.alternativePlayerLabel,
  });

  final bool playing;
  final bool buffering;
  final bool recovering;
  final bool completed;
  final bool controlsVisible;
  final Future<void> Function() onPlay;
  final VoidCallback? onAlternativePlayer;
  final String alternativePlayerLabel;

  @override
  Widget build(BuildContext context) {
    if (completed) return const SizedBox.shrink();

    if (buffering) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IgnorePointer(
              child: _BufferingBadge(
                label: recovering ? 'восстанавливаем видео' : 'загружаем видео',
              ),
            ),
            if (recovering && onAlternativePlayer != null) ...[
              const SizedBox(height: 12),
              GradientButton(
                label: alternativePlayerLabel,
                icon: AppIcons.playCircle,
                ghost: true,
                onTap: onAlternativePlayer,
                height: 40,
              ),
            ],
          ],
        ),
      );
    }

    if (!playing) {
      return Center(
        child: AnimatedOpacity(
          opacity: controlsVisible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: PlayerPlayButton(
            playing: false,
            onPressed: () => unawaited(onPlay()),
            big: true,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _BufferingBadge extends StatelessWidget {
  const _BufferingBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.accentBright,
          ),
        ),
        const SizedBox(width: 11),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 12,
              color: AppColors.textSoft,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Full-surface loading state displayed before a playable stream is ready.
class PlayerLoadingView extends StatelessWidget {
  const PlayerLoadingView({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 34,
            height: 34,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 18),
          Text(
            'загружаем серию',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w500,
              fontSize: 13,
              letterSpacing: -0.2,
              color: AppColors.textSoft.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    ),
  );
}
