import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/player/models/player_seek_feedback_data.dart';
import 'package:anishka/utils/format.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

export 'package:anishka/ui/player/models/player_seek_feedback_data.dart';

/// Displays the seek feedback emitted by the playback screen.
class PlayerSeekFeedback extends StatefulWidget {
  const PlayerSeekFeedback({super.key, required this.feedback});

  final ValueListenable<PlayerSeekFeedbackData?> feedback;

  @override
  State<PlayerSeekFeedback> createState() => _PlayerSeekFeedbackState();
}

class _PlayerSeekFeedbackState extends State<PlayerSeekFeedback> {
  PlayerSeekFeedbackData? _data;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _data = widget.feedback.value;
    _visible = _data != null;
    widget.feedback.addListener(_sync);
  }

  @override
  void didUpdateWidget(PlayerSeekFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.feedback != widget.feedback) {
      oldWidget.feedback.removeListener(_sync);
      widget.feedback.addListener(_sync);
      _sync();
    }
  }

  @override
  void dispose() {
    widget.feedback.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final value = widget.feedback.value;
    if (value == null) {
      if (_visible) setState(() => _visible = false);
      return;
    }
    setState(() {
      _data = value;
      _visible = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.center,
        child: AnimatedOpacity(
          opacity: _visible && data != null ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: AnimatedScale(
            scale: _visible ? 1 : 0.94,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: data == null
                ? const SizedBox.shrink()
                : _SeekFeedbackCard(data: data),
          ),
        ),
      ),
    );
  }
}

class _SeekFeedbackCard extends StatelessWidget {
  const _SeekFeedbackCard({required this.data});

  final PlayerSeekFeedbackData data;

  @override
  Widget build(BuildContext context) {
    final forward = data.delta >= Duration.zero;
    final seconds = (data.delta.inMilliseconds.abs() / 1000).round();
    final amount = seconds == 0 ? '0 с' : '${forward ? '+' : '−'}$seconds с';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 13, 20, 13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            forward ? AppIcons.arrowRight : AppIcons.arrowLeft,
            size: 27,
            color: AppColors.accentBright,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                amount,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 23,
                  letterSpacing: -0.5,
                  color: Colors.white,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'к ${formatDuration(data.target)}',
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 11,
                  color: AppColors.textSoft,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
