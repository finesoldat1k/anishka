import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a next-episode or finished action near the end of playback.
class PlayerEpisodeEndAction extends StatelessWidget {
  const PlayerEpisodeEndAction({
    super.key,
    required this.position,
    required this.duration,
    required this.fallbackDuration,
    required this.leadDuration,
    required this.completed,
    required this.hasNext,
    required this.onNext,
    required this.onFinished,
  });

  final ValueListenable<Duration> position;
  final ValueListenable<Duration> duration;
  final Duration fallbackDuration;
  final Duration leadDuration;
  final bool completed;
  final bool hasNext;
  final VoidCallback? onNext;
  final VoidCallback onFinished;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Duration>(
    valueListenable: position,
    builder: (context, current, _) => ValueListenableBuilder<Duration>(
      valueListenable: duration,
      builder: (context, known, _) {
        final total = known > Duration.zero ? known : fallbackDuration;
        if (!completed && total <= Duration.zero) {
          return const SizedBox.shrink();
        }

        final remaining = Duration(
          milliseconds: (total.inMilliseconds - current.inMilliseconds).clamp(
            0,
            total.inMilliseconds,
          ),
        );
        final shouldShow =
            completed ||
            (leadDuration == Duration.zero
                ? remaining == Duration.zero
                : remaining <= leadDuration);
        if (!shouldShow) return const SizedBox.shrink();

        final progress = completed || leadDuration == Duration.zero
            ? 1.0
            : (leadDuration.inMilliseconds - remaining.inMilliseconds) /
                  leadDuration.inMilliseconds;
        return PlayerCompletionAction(
          hasNext: hasNext,
          progress: progress,
          label: completed
              ? null
              : hasNext
              ? 'следующая серия'
              : 'вы досмотрели аниме',
          onPressed: hasNext ? onNext ?? () {} : onFinished,
        );
      },
    ),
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
