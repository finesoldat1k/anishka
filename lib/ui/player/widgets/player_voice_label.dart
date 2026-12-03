import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:material_ui/material_ui.dart';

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
