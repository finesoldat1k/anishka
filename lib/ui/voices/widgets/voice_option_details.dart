import 'package:anishka/data/models/anime_source.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/voices/widgets/voice_tags.dart';
import 'package:material_ui/material_ui.dart';

class VoiceOptionDetails extends StatelessWidget {
  const VoiceOptionDetails({
    super.key,
    required this.source,
    required this.current,
    required this.lastEpisode,
    required this.compact,
  });

  final AnimeSource source;
  final bool current;
  final int? lastEpisode;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final voice = source.voiceover;
    final episodeCount = source.episodes.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              voice.title.toLowerCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 13.5 : 15,
                letterSpacing: -0.3,
                color: AppColors.text,
              ),
            ),
            if (current)
              VoiceTag(
                label: lastEpisode == null
                    ? 'выбрано'
                    : 'смотрели · $lastEpisode серия',
                color: AppColors.planned,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          voice.subtitle.toLowerCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 11,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 7),
        VoiceTranslationTags(translation: voice.translation),
        const SizedBox(height: 7),
        Wrap(
          spacing: 7,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            VoiceTag(label: source.sourceType, color: AppColors.textMuted),
            Text(
              '$episodeCount ${_episodesLabel(episodeCount)}',
              style: TextStyle(
                fontFamily: AppFonts.body,
                fontSize: 10.5,
                color: AppColors.textFaint,
              ),
            ),
            if (voice.participants.isNotEmpty) ...[
              Text(
                '·',
                style: TextStyle(color: AppColors.textFaint, fontSize: 10.5),
              ),
              Text(
                voice.participants.take(3).join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 10.5,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  String _episodesLabel(int count) {
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return 'серия';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      return 'серии';
    }
    return 'серий';
  }
}
