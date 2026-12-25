import 'package:anishka/data/models/anime_episode.dart';
import 'package:anishka/data/models/voiceover.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_theme.dart';
import 'package:anishka/ui/core/widgets/subpage_header.dart';
import 'package:anishka/ui/core/widgets/voice_avatar.dart';
import 'package:anishka/utils/format.dart';
import 'package:material_ui/material_ui.dart';

class EpisodeHeader extends StatelessWidget {
  const EpisodeHeader({
    super.key,
    required this.title,
    required this.voice,
    required this.episodes,
    required this.loading,
    required this.compact,
  });

  final String? title;
  final VoiceoverInfo? voice;
  final List<AnimeEpisode> episodes;
  final bool loading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return SubpageHeaderSkeleton(compact: compact, summary: true);
    }
    final voice = this.voice;
    return SubpageHeader(
      eyebrow: 'выбор серии · шаг 2 из 2',
      eyebrowColor: Color.lerp(AppColors.planned, AppColors.text, .42),
      title: voice?.title ?? 'серии',
      subtitle: title == null
          ? null
          : '$title · ${episodes.isEmpty ? 'серии не найдены' : episodesLabel(episodes.length)}',
      compact: compact,
      leading: voice == null
          ? null
          : VoiceAvatar(
              title: voice.title,
              logoUrl: voice.logoUrl,
              source: voice.source,
              size: compact ? 42 : 50,
            ),
      trailing: voice == null
          ? null
          : _VoiceBadge(
              voice: voice,
              episodes: episodes.length,
              duration: episodes.fold<int>(
                0,
                (sum, episode) => sum + (episode.durationSeconds ?? 0),
              ),
            ),
    );
  }
}

class _VoiceBadge extends StatelessWidget {
  const _VoiceBadge({
    required this.voice,
    required this.episodes,
    required this.duration,
  });

  final VoiceoverInfo voice;
  final int episodes;
  final int duration;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      voice.sourceName,
      episodesLabel(episodes),
      if (duration > 0) formatDuration(Duration(seconds: duration)),
    ];
    return Container(
      key: const ValueKey('voice-episodes-summary'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            parts.join(' · ').toLowerCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 10,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            voice.translation.label,
            style: TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 10,
              height: 1.4,
              color: AppColors.textSoft,
            ),
          ),
        ],
      ),
    );
  }
}
