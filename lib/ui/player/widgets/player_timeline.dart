import 'dart:math' as math;

import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/view_models/frame_preview_controller.dart';
import 'package:anishka/ui/player/widgets/player_seek_bar.dart';
import 'package:anishka/utils/format.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Timeline, frame preview and duration labels for the bottom panel.
class PlayerTimeline extends StatelessWidget {
  const PlayerTimeline({
    super.key,
    required this.position,
    required this.preview,
    required this.onHoverChanged,
    required this.duration,
    required this.buffer,
    required this.dragPosition,
    required this.fallbackDuration,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final ValueListenable<Duration> position;
  final FramePreviewController? preview;
  final ValueChanged<bool> onHoverChanged;
  final ValueListenable<Duration> duration;
  final ValueListenable<Duration> buffer;
  final ValueListenable<Duration?> dragPosition;
  final Duration fallbackDuration;
  final VoidCallback onSeekStart;
  final ValueChanged<Duration> onSeekChanged;
  final ValueChanged<Duration> onSeekEnd;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: position,
      builder: (context, current, _) {
        return ValueListenableBuilder<Duration>(
          valueListenable: duration,
          builder: (context, known, _) {
            return ValueListenableBuilder<Duration>(
              valueListenable: buffer,
              builder: (context, buffered, _) {
                return ValueListenableBuilder<Duration?>(
                  valueListenable: dragPosition,
                  builder: (context, dragging, _) {
                    final total = known > Duration.zero
                        ? known
                        : fallbackDuration;
                    final totalMs = total.inMilliseconds;
                    final shown = dragging ?? current;
                    final valueMs = totalMs <= 0
                        ? 0.0
                        : shown.inMilliseconds.clamp(0, totalMs).toDouble();
                    final bufferMs = totalMs <= 0
                        ? 0.0
                        : math
                              .max(buffered.inMilliseconds, valueMs.round())
                              .clamp(0, totalMs)
                              .toDouble();

                    final currentLabel = Text(
                      formatDuration(shown),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSoft,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    );
                    final seekBar = SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 6,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 14,
                        ),
                        secondaryActiveTrackColor: Colors.white.withValues(
                          alpha: 0.20,
                        ),
                      ),
                      child: PlayerSeekBar(
                        preview: preview,
                        onHoverChanged: onHoverChanged,
                        value: valueMs,
                        total: totalMs.toDouble(),
                        buffer: bufferMs,
                        onStart: (value) {
                          onSeekStart();
                          onSeekChanged(Duration(milliseconds: value.round()));
                        },
                        onChanged: (value) => onSeekChanged(
                          Duration(milliseconds: value.round()),
                        ),
                        onEnd: (value) =>
                            onSeekEnd(Duration(milliseconds: value.round())),
                      ),
                    );
                    final totalLabel = Text(
                      totalMs <= 0 ? '—:—' : formatDuration(total),
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    );
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final labelWidth = math.max(
                          52.0,
                          MediaQuery.textScalerOf(context).scale(10.5) * 7,
                        );
                        if (constraints.maxWidth < 480 ||
                            labelWidth * 2 > constraints.maxWidth * 0.35) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              seekBar,
                              Row(
                                children: [
                                  currentLabel,
                                  const Spacer(),
                                  totalLabel,
                                ],
                              ),
                            ],
                          );
                        }
                        return Row(
                          children: [
                            SizedBox(width: labelWidth, child: currentLabel),
                            const SizedBox(width: 8),
                            Expanded(child: seekBar),
                            const SizedBox(width: 8),
                            SizedBox(width: labelWidth, child: totalLabel),
                          ],
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
