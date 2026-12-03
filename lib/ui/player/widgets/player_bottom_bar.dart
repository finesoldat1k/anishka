import 'dart:async';

import 'package:anishka/ui/player/view_models/frame_preview_controller.dart';
import 'package:anishka/ui/player/widgets/player_bottom_controls.dart';
import 'package:anishka/ui/player/widgets/player_completion.dart';
import 'package:anishka/ui/player/widgets/player_control_panel.dart';
import 'package:anishka/ui/player/widgets/player_timeline.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom playback controls connected to the screen through callbacks.
class PlayerBottomBar extends StatelessWidget {
  const PlayerBottomBar({
    super.key,
    required this.visible,
    required this.onActivity,
    required this.preview,
    required this.onHoverChanged,
    required this.compact,
    required this.playing,
    required this.completed,
    required this.onFinished,
    required this.leadDuration,
    required this.hasPrevious,
    required this.hasNext,
    required this.volume,
    required this.rate,
    required this.immersive,
    required this.showImmersive,
    required this.position,
    required this.duration,
    required this.buffer,
    required this.dragPosition,
    required this.fallbackDuration,
    required this.onTogglePlay,
    required this.onPrevious,
    required this.onNext,
    required this.onSeekBack,
    required this.onSeekForward,
    required this.skipDuration,
    required this.onSkip,
    required this.onVolume,
    required this.onToggleMute,
    required this.onRate,
    required this.onImmersive,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final bool visible;
  final VoidCallback onActivity;
  final FramePreviewController? preview;
  final ValueChanged<bool> onHoverChanged;
  final bool compact;
  final bool playing;
  final bool completed;
  final VoidCallback onFinished;
  final Duration leadDuration;
  final bool hasPrevious;
  final bool hasNext;
  final double volume;
  final double rate;
  final bool immersive;
  final bool showImmersive;
  final ValueListenable<Duration> position;
  final ValueListenable<Duration> duration;
  final ValueListenable<Duration> buffer;
  final ValueListenable<Duration?> dragPosition;
  final Duration fallbackDuration;
  final Future<void> Function() onTogglePlay;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final Future<void> Function() onSeekBack;
  final Future<void> Function() onSeekForward;
  final ValueChanged<double> onVolume;
  final Future<void> Function() onToggleMute;
  final VoidCallback onRate;
  final Duration skipDuration;
  final Future<void> Function() onSkip;
  final Future<void> Function() onImmersive;
  final VoidCallback onSeekStart;
  final ValueChanged<Duration> onSeekChanged;
  final ValueChanged<Duration> onSeekEnd;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: IgnorePointer(
          ignoring: !visible,
          child: PlayerControlPanel(
            key: const ValueKey('player-bottom-panel'),
            onActivity: onActivity,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xCC000000),
                    Color(0x59000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 0.5, 1],
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                compact ? 14 : 26,
                28,
                compact ? 14 : 26,
                10,
              ),
              child: SafeArea(
                top: false,
                child: PlayerBottomControls(
                  seekBar: PlayerTimeline(
                    preview: preview,
                    onHoverChanged: onHoverChanged,
                    position: position,
                    duration: duration,
                    buffer: buffer,
                    dragPosition: dragPosition,
                    fallbackDuration: fallbackDuration,
                    onSeekStart: onSeekStart,
                    onSeekChanged: onSeekChanged,
                    onSeekEnd: onSeekEnd,
                  ),
                  playing: playing,
                  completed: completed,
                  completionAction: PlayerEpisodeEndAction(
                    position: position,
                    duration: duration,
                    fallbackDuration: fallbackDuration,
                    leadDuration: leadDuration,
                    completed: completed,
                    hasNext: hasNext,
                    onNext: onNext,
                    onFinished: onFinished,
                  ),
                  volume: volume,
                  rate: rate,
                  skipDuration: skipDuration,
                  onPlay: () => unawaited(onTogglePlay()),
                  onPrevious: hasPrevious ? onPrevious : null,
                  onNext: hasNext ? onNext : null,
                  onSeekBack: () => unawaited(onSeekBack()),
                  onSeekForward: () => unawaited(onSeekForward()),
                  onSkip: () => unawaited(onSkip()),
                  onVolume: onVolume,
                  onMute: () => unawaited(onToggleMute()),
                  onSpeed: onRate,
                  immersive: immersive,
                  onFullscreen: showImmersive
                      ? () => unawaited(onImmersive())
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
